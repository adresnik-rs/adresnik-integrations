<?php
// Search and Verify from a server with PHP 8 and its curl extension (no other dependencies).
//
//   export ADRESNIK_SECRET_KEY=sk_…        (from the environment, never from the code or the repository)
//   php adresnik.php search "Gramšijeva 4a, Novi Beograd"
//   php adresnik.php verify "Nemanjina 22, Beograd"
//
// ADRESNIK_BASE_URL names another address of the service for testing; ADRESNIK_CLIENT the X-Client label.

declare(strict_types=1);

final class AdresnikError extends RuntimeException
{
    public function __construct(public int $status, public ?string $errorCode, public ?string $requestId, public ?int $retryAfter, string $text)
    {
        parent::__construct(($errorCode ?? "HTTP $status") . ": $text (request " . ($requestId ?? 'unknown') . ')');
    }
}

// No usable answer at all: nothing to read a code from. The same request may work later.
final class AdresnikUnreachable extends RuntimeException
{
}

// curl does not follow redirects unless told to, so the key never goes to another address.
function adresnik_post(string $path, array $body, int $attempt = 1): array
{
    $base = rtrim(getenv('ADRESNIK_BASE_URL') ?: 'https://adresnik.rs', '/');
    $key = getenv('ADRESNIK_SECRET_KEY') ?: '';
    $headers = ['Content-Type: application/json', 'Accept: application/json', 'X-Client: ' . (getenv('ADRESNIK_CLIENT') ?: 'skills-example')];
    if ($key !== '') {
        $headers[] = 'Authorization: Bearer ' . $key;
    }
    $retryAfter = null;
    $curl = curl_init($base . $path);
    curl_setopt_array($curl, [
        CURLOPT_POST => true,
        CURLOPT_POSTFIELDS => json_encode($body, JSON_UNESCAPED_UNICODE),
        CURLOPT_HTTPHEADER => $headers,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT => 10,
        CURLOPT_HEADERFUNCTION => function ($curl, string $line) use (&$retryAfter): int {
            if (stripos($line, 'Retry-After:') === 0) {
                $value = trim(substr($line, strlen('Retry-After:')));
                $retryAfter = ctype_digit($value) && (int) $value > 0 ? (int) $value : null;
            }
            return strlen($line);
        },
    ]);
    $raw = curl_exec($curl);
    if ($raw === false) {
        throw new AdresnikUnreachable('the service could not be reached, or did not answer within 10 seconds');
    }
    $status = (int) curl_getinfo($curl, CURLINFO_RESPONSE_CODE);
    curl_close($curl);
    $answer = json_decode((string) $raw, true);
    if ($status === 200) {
        if (!is_array($answer)) {
            throw new AdresnikUnreachable('the answer (HTTP 200) is not JSON');
        }
        return $answer;
    }
    if (!is_array($answer)) {
        $answer = [];
    }
    $code = $answer['code'] ?? null;
    // Act on the code, not the status. These two succeed unchanged after a short wait; try once more.
    if (($code === 'RATE_LIMITED' || $code === 'SERVICE_BUSY') && $attempt === 1) {
        sleep($retryAfter ?: 1);
        return adresnik_post($path, $body, 2);
    }
    throw new AdresnikError($status, $code, $answer['request_id'] ?? null, $retryAfter, $answer['message'] ?? '');
}

function adresnik_search(string $text): void
{
    $suggestions = adresnik_post('/v1/addresses/search', ['query' => $text, 'limit' => 5])['suggestions'];
    foreach ($suggestions as $s) {
        // A street alone has address_id null.
        echo $s['type'], "\t", $s['address_id'] ?? '-', "\t", $s['text'], "\n";
    }
    if ($suggestions === []) {
        echo "no suggestions\n";
    }
}

function adresnik_verify(string $text): void
{
    $result = adresnik_post('/v1/addresses/verify', ['query' => $text]);
    switch ($result['match_quality']) {
        case 'FULL':
            echo "accept: address {$result['address']['id']}, RGZ code {$result['address']['rgz_address_code']}\n";
            break;
        case 'APPROXIMATE':
            echo "accept, flag for review: address {$result['address']['id']}\n";
            break;
        case 'STREET_ONLY':
            echo "keep the street {$result['street']['id']} ({$result['street']['name_latin']}), ask for the number: {$result['house_number_match']}\n";
            break;
        case 'AMBIGUOUS':
            echo "ask which one:\n";
            foreach ($result['alternatives'] as $alternative) {
                echo '  ', $alternative['text'], "\n";
            }
            break;
        default: // NOT_FOUND, and any value added later
            if (($result['reason'] ?? null) === 'PLACE_WITHOUT_ADDRESSES') {
                echo "leave unmatched: the register has no addresses there\n";
            } else {
                echo "leave unmatched ({$result['match_quality']})\n";
            }
    }
}

$operation = $argv[1] ?? '';
$text = trim($argv[2] ?? '');
if (!in_array($operation, ['search', 'verify'], true) || $text === '') {
    fwrite(STDERR, "usage: php adresnik.php search|verify \"<address text>\"\n");
    exit(2);
}
// Checked here, before sending: a refused request (400 INVALID_QUERY) counts against the daily limit too.
$length = preg_match_all('/./us', $text);
if ($length === false || $length < 2 || $length > 200) {
    fwrite(STDERR, "the text must be UTF-8 and have 2 to 200 characters; nothing was sent\n");
    exit(2);
}
if ((getenv('ADRESNIK_SECRET_KEY') ?: '') === '') {
    fwrite(STDERR, "ADRESNIK_SECRET_KEY is not set: sending no key (the service answers 401 AUTHENTICATION_REQUIRED).\n");
}
try {
    $operation === 'search' ? adresnik_search($text) : adresnik_verify($text);
} catch (AdresnikUnreachable $error) {
    fwrite(STDERR, $error->getMessage() . "; try again later\n");
    exit(1);
} catch (AdresnikError $error) {
    fwrite(STDERR, $error->getMessage() . "\n");
    if ($error->errorCode === 'DAILY_LIMIT_REACHED') {
        fwrite(STDERR, "the daily limit starts again in {$error->retryAfter} seconds (midnight in Belgrade)\n");
    }
    exit(1);
}
