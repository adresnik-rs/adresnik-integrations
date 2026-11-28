#!/bin/sh
# Search and Verify from a server with curl.
#
#   export ADRESNIK_SECRET_KEY=sk_…        (from the environment, never from the script or the repository)
#   sh adresnik.sh search "Gramšijeva 4a, Novi Beograd"
#   sh adresnik.sh verify "Nemanjina 22, Beograd"
#
# ADRESNIK_BASE_URL names another address of the service for testing; ADRESNIK_CLIENT the X-Client label.
# The answer's JSON is printed as it came; on any status but 200 the script prints the error's code and fails.
set -eu

base="${ADRESNIK_BASE_URL:-https://adresnik.rs}"
base="${base%/}"
key="${ADRESNIK_SECRET_KEY:-}"
client="${ADRESNIK_CLIENT:-skills-example}"

case "${1:-}" in
  search|verify) operation="$1" ;;
  *) echo 'usage: sh adresnik.sh search|verify "<address text>"' >&2; exit 2 ;;
esac
[ -n "${2:-}" ] || { echo 'usage: sh adresnik.sh search|verify "<address text>"' >&2; exit 2; }

# The text goes in a JSON body, never in the URL. For JSON, control characters (a tab, a line break) become
# spaces, and backslashes and double quotes are escaped.
plain=$(printf '%s' "$2" | LC_ALL=C tr '\000-\037\177' '[ *]')
# Characters, not bytes, whatever the locale: the bytes that continue a UTF-8 character are left out of the count.
length=$(printf '%s' "${plain}" | LC_ALL=C tr -d '\200-\277' | wc -c | tr -d ' ')
# Checked here, before sending: a refused request (400 INVALID_QUERY) counts against the daily limit too.
if [ "${length}" -lt 2 ] || [ "${length}" -gt 200 ]; then
  echo 'the text must have 2 to 200 characters; nothing was sent' >&2
  exit 2
fi
text=$(printf '%s' "${plain}" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
if [ "${operation}" = search ]; then
  body="{\"query\":\"${text}\",\"limit\":5}"
else
  body="{\"query\":\"${text}\"}"
fi

answer=$(mktemp)
headers=$(mktemp)
trap 'rm -f "${answer}" "${headers}"' EXIT

unreachable() {
  echo 'the service could not be reached, or did not answer within 10 seconds; try again later' >&2
  exit 1
}

# No redirect is followed (curl follows none unless told to), so the key never goes to another address.
# The key is passed in a header read from standard input, so that it does not appear in the process list.
if [ -n "${key}" ]; then
  status=$(printf 'Authorization: Bearer %s\n' "${key}" | curl -sS -m 10 -o "${answer}" -D "${headers}" -w '%{http_code}' \
    -X POST -H @- -H 'Content-Type: application/json' -H "X-Client: ${client}" -d "${body}" "${base}/v1/addresses/${operation}") || unreachable
else
  echo 'ADRESNIK_SECRET_KEY is not set: sending no key (the service answers 401 AUTHENTICATION_REQUIRED).' >&2
  status=$(curl -sS -m 10 -o "${answer}" -D "${headers}" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -H "X-Client: ${client}" -d "${body}" "${base}/v1/addresses/${operation}") || unreachable
fi

if [ "${status}" = 200 ]; then
  cat "${answer}"
  echo
  exit 0
fi

# Every error has the same body: code, message, request_id. Act on the code.
code=$(sed -n 's/.*"code"[[:space:]]*:[[:space:]]*"\([A-Z_]*\)".*/\1/p' "${answer}")
request_id=$(sed -n 's/.*"request_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "${answer}")
retry_after=$(tr -d '\r' < "${headers}" | sed -n 's/^[Rr]etry-[Aa]fter:[[:space:]]*//p')
echo "HTTP ${status} ${code:-no code} (request ${request_id:-unknown})" >&2
case "${code}" in
  RATE_LIMITED|SERVICE_BUSY) echo "send the same request again in ${retry_after:-1} seconds" >&2 ;;
  DAILY_LIMIT_REACHED) echo "the daily limit starts again in ${retry_after} seconds (midnight in Belgrade)" >&2 ;;
  *)
    case "${status}" in
      # Any 5xx, with a code this script knows or not (INTERNAL_ERROR, the 503s), or with no JSON body at all.
      5??) echo 'the service could not answer now: retry later with a back-off' >&2 ;;
      *) echo 'change the request (or the key) before sending it again' >&2 ;;
    esac ;;
esac
exit 1
