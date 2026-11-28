// Search and Verify from a server with Node 18 or later (built-in fetch, no dependencies).
//
//   export ADRESNIK_SECRET_KEY=sk_…        (from the environment, never from the code or the repository)
//   node adresnik.mjs search "Gramšijeva 4a, Novi Beograd"
//   node adresnik.mjs verify "Nemanjina 22, Beograd"
//
// ADRESNIK_BASE_URL names another address of the service for testing; ADRESNIK_CLIENT the X-Client label.

const BASE = (process.env.ADRESNIK_BASE_URL || "https://adresnik.rs").replace(/\/+$/, "");
const KEY = process.env.ADRESNIK_SECRET_KEY || "";
const CLIENT = process.env.ADRESNIK_CLIENT || "skills-example";

// No usable answer at all: nothing to read a code from. The same request may work later.
class UnreachableError extends Error {}

class AdresnikError extends Error {
  constructor(status, body, retryAfter) {
    super(`${body.code || "HTTP " + status}: ${body.message || ""} (request ${body.request_id || "unknown"})`);
    Object.assign(this, { status, code: body.code, requestId: body.request_id, retryAfter });
  }
}

async function post(path, body, attempt = 1) {
  const headers = { "Content-Type": "application/json", Accept: "application/json", "X-Client": CLIENT };
  if (KEY) headers.Authorization = `Bearer ${KEY}`;
  let response;
  try {
    // No redirect is followed, so that the key never goes to another address; 10 seconds at most.
    response = await fetch(BASE + path, {
      method: "POST",
      headers,
      body: JSON.stringify(body),
      redirect: "manual",
      signal: AbortSignal.timeout(10000),
    });
  } catch (error) {
    throw new UnreachableError(error.name === "TimeoutError" ? "no answer within 10 seconds" : "the service could not be reached");
  }
  const answer = await response.json().catch(() => null);
  if (response.status === 200) {
    if (answer === null || typeof answer !== "object") throw new UnreachableError("the answer (HTTP 200) is not JSON");
    return answer;
  }
  return refused(response, answer || {}, path, body, attempt);
}

async function refused(response, answer, path, body, attempt) {
  const retryAfter = Number(response.headers.get("Retry-After")) || null;
  // Act on the code, not the status. These two succeed unchanged after a short wait; try once more.
  if ((answer.code === "RATE_LIMITED" || answer.code === "SERVICE_BUSY") && attempt === 1) {
    await new Promise((resolve) => setTimeout(resolve, (retryAfter || 1) * 1000));
    return post(path, body, 2);
  }
  throw new AdresnikError(response.status, answer, retryAfter);
}

async function search(text) {
  const { suggestions } = await post("/v1/addresses/search", { query: text, limit: 5 });
  for (const s of suggestions) {
    // A street alone has address_id null.
    console.log(`${s.type}\t${s.address_id ?? "-"}\t${s.text}`);
  }
  if (suggestions.length === 0) console.log("no suggestions");
}

async function verify(text) {
  const result = await post("/v1/addresses/verify", { query: text });
  switch (result.match_quality) {
    case "FULL":
      console.log(`accept: address ${result.address.id}, RGZ code ${result.address.rgz_address_code}`);
      break;
    case "APPROXIMATE":
      console.log(`accept, flag for review: address ${result.address.id}`);
      break;
    case "STREET_ONLY":
      console.log(`keep the street ${result.street.id} (${result.street.name_latin}), ask for the number: ${result.house_number_match}`);
      break;
    case "AMBIGUOUS":
      console.log("ask which one:");
      for (const a of result.alternatives) console.log(`  ${a.text}`);
      break;
    default: // NOT_FOUND, and any value added later
      if (result.reason === "PLACE_WITHOUT_ADDRESSES") console.log("leave unmatched: the register has no addresses there");
      else console.log(`leave unmatched (${result.match_quality})`);
  }
}

const [operation, typed] = process.argv.slice(2);
const text = (typed || "").trim();
if (!["search", "verify"].includes(operation) || !text) {
  console.error('usage: node adresnik.mjs search|verify "<address text>"');
  process.exit(2);
}
// Checked here, before sending: a refused request (400 INVALID_QUERY) counts against the daily limit too.
if ([...text].length < 2 || [...text].length > 200) {
  console.error("the text must have 2 to 200 characters; nothing was sent");
  process.exit(2);
}
if (!KEY) console.error("ADRESNIK_SECRET_KEY is not set: sending no key (the service answers 401 AUTHENTICATION_REQUIRED).");

try {
  await (operation === "search" ? search(text) : verify(text));
} catch (error) {
  if (error instanceof UnreachableError) {
    console.error(`${error.message}; try again later`);
    process.exit(1);
  }
  if (!(error instanceof AdresnikError)) throw error;
  console.error(error.message);
  if (error.code === "DAILY_LIMIT_REACHED") console.error(`the daily limit starts again in ${error.retryAfter} seconds (midnight in Belgrade)`);
  process.exit(1);
}
