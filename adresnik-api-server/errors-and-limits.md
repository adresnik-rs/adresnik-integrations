# Adresnik errors, limits, and retries

Every error has the same body, whatever the endpoint:

```json
{"code": "INVALID_QUERY", "message": "Query must contain at least 2 characters", "request_id": "…"}
```

Act on `code`. `message` is for people and may be reworded. `request_id` equals the `X-Request-Id` header; log it.

## By code

| Status | `code` | Meaning | Do |
|---|---|---|---|
| 400 | `INVALID_QUERY` | query shorter than 2 or longer than 200 characters, or missing | fix the input; validate before sending |
| 400 | `INVALID_LIMIT` | `limit` out of range (it is refused, not adjusted) | fix the request |
| 400 | `INVALID_COORDINATES` | only one of `lat` and `lon`, or a point not on the globe | fix the request |
| 400 | `INVALID_RADIUS` | radius not above 0 or above 1,000 metres | fix the request |
| 400 | `MISSING_PARAMETER` | a required value is absent (`lat` or `lon` of Address at a location) | fix the request |
| 400 | `INVALID_PARAMETER` | Get's identifier is not a whole number | fix the request |
| 400 | `INVALID_BODY` | the body is absent, not JSON, or has a field of the wrong type | fix the request |
| 400 | `INVALID_REQUEST` | the request is not acceptable in another way (a code every endpoint may use) | fix the request |
| 401 | `AUTHENTICATION_REQUIRED` | no key, or a key that is malformed, unknown, or revoked (one code for all) | check that the key is set and current; with `WWW-Authenticate: Bearer` |
| 403 | `ACCOUNT_BLOCKED` | the key's account is blocked | do not retry; a retry does not change it |
| 403 | `ORIGIN_NOT_ALLOWED` | a secret key came with a browser's `Origin`; or a public key without an `Origin` or from a website not listed for it | on a server: send no `Origin` with a secret key; in a page: public key and a listed website |
| 403 | `ENDPOINT_NOT_ALLOWED` | the account's plan does not allow this endpoint (https://adresnik.rs/plans); or a public key on anything but Search | use an endpoint the plan allows, or a secret key from a server; where the call is optional, go on without it |
| 404 | `ADDRESS_NOT_FOUND` | no address of the release in use has this identifier (the register removes addresses now and then) | look the address up again from its text |
| 404 | `NOT_FOUND` | no such path (there is nothing under `/v1` but the five endpoints, the release's attribution, and the OpenAPI document) | fix the path |
| 405 | `METHOD_NOT_ALLOWED` | a `GET` where a `POST` with a JSON body is needed (`Allow: POST`) | send a `POST` |
| 406 | `NOT_ACCEPTABLE` | the request's `Accept` header leaves no form the answer can take | send `Accept: application/json`, or none |
| 413 | `REQUEST_TOO_LARGE` | a body longer than 64 KB | the request is wrong; no endpoint takes more than a few KB |
| 415 | `UNSUPPORTED_MEDIA_TYPE` | the body's `Content-Type` is not one the endpoint takes | send `Content-Type: application/json` |
| 429 | `DAILY_LIMIT_REACHED` | a daily limit of the account is reached | stop until `Retry-After` seconds have passed (midnight in Belgrade) |
| 429 | `RATE_LIMITED` | the plan's limit per second or per minute is reached | wait `Retry-After` seconds (at least 1), send again |
| 500 | `INTERNAL_ERROR` | the service failed | retry with a back-off |
| 503 | `SERVICE_BUSY` | as many requests at once as the service allows, from all its clients together; `Retry-After: 1` | wait 1 second, send again; then 2, 4, 8 seconds |
| 503 | `AUTHENTICATION_UNAVAILABLE` | the key could not be checked at the moment (it never means the key is wrong) | retry with a back-off |
| 503 | `LIMIT_CHECK_UNAVAILABLE` | the request could not be counted at the moment (it never means a limit is reached) | retry with a back-off |
| 503 | `DATASET_NOT_AVAILABLE` | no release of the data is active at the moment | retry with a back-off |
| 503 | `SEARCH_NOT_AVAILABLE` | Search, Verify, and Place search: search is still being prepared for the current release of the data | retry with a back-off |
| 503 | `SERVICE_UNAVAILABLE` | the service cannot answer at the moment (a code every endpoint may use) | retry with a back-off |

The contract names `INVALID_REQUEST`, `NOT_FOUND`, `NOT_ACCEPTABLE`, `UNSUPPORTED_MEDIA_TYPE`, and `SERVICE_UNAVAILABLE` by code and status only; their rows above give the usual meaning of the status. The contract also names `INVALID_OFFSET` (400) among the codes every endpoint may use; no endpoint of version 1 takes an offset. Codes may be added. Treat an unknown code by its status: 4xx, change the request; 5xx, the same request may work later.

## Daily limits

- Each request with a key to one of the five endpoints counts against the daily limits of the account's plan: a general limit across all five and, for some endpoints, a limit of their own. All keys of one account share them, public and secret alike.
- The day is the calendar day in Belgrade (Europe/Belgrade), whatever your time zone.
- When a limit applies, every counted answer says what is left: `RateLimit-Limit` (the limit the request was counted against), `RateLimit-Remaining` (requests left today after this one), `RateLimit-Reset` (seconds until midnight in Belgrade). A plan without limits gets none of these headers. On a 5xx answer ignore them.
- Over a limit: 429 `DAILY_LIMIT_REACHED` with `Retry-After` (seconds until midnight in Belgrade) and `RateLimit-Remaining: 0`. The message says whether the general limit or the endpoint's own is reached; with the endpoint's own, the other endpoints still answer. A 429 counts nothing, so retrying before `Retry-After` changes nothing.
- What counts: every answer of the endpoint, 2xx and 4xx alike (a 400 for a query too short counts). A 5xx answer is taken back. The key's refusals (401, 403), the 429s, and the 503s about the key or the count never count.
- Search called as people type costs about one request per keystroke once two characters are typed, fewer with a pause before asking. Plan for the number of addresses typed a day, not the number of forms sent.
- The plans and their numbers: https://adresnik.rs/plans. They can change, so read the headers.

## Limits per second and per minute

- A plan may also limit requests per second and per minute, across the five endpoints, counted per account (all its keys together).
- Over one: 429 `RATE_LIMITED` with `Retry-After`, the whole seconds to wait (at least 1). No `RateLimit-*` headers; not counted against the day.
- It is a steady rate with bursts: after a quiet moment up to the plan's number at once, then requests pass at the steady rate.
- A 429 is either `DAILY_LIMIT_REACHED` (come back after midnight in Belgrade) or `RATE_LIMITED` (come back in seconds): tell them apart by the code. A `RATE_LIMITED` may come after a `DAILY_LIMIT_REACHED` too; keep obeying the daily one until its `Retry-After` has passed.
- Bulk work (cleaning a file of addresses) should send one request at a time or a few at once, not retry in a tight loop.

## A retry policy that fits

```text
200                      → use the answer
429 RATE_LIMITED         → wait Retry-After seconds, send again (a few times at most)
429 DAILY_LIMIT_REACHED  → stop until Retry-After seconds have passed; tell the user or queue the work
503 SERVICE_BUSY         → wait 1 s, then 2, 4, 8 s
503 (other), 500         → back off, seconds to minutes; give up after a few tries and report request_id
401, 403                 → do not retry; report a configuration problem (never print the key);
                           for 403 ENDPOINT_NOT_ALLOWED on an optional check, go on without it
404 ADDRESS_NOT_FOUND    → the address is gone or never existed: verify its text again
other 4xx                → do not retry; fix the request
```

When the service cannot be reached or keeps failing, let the user's work go on without it where that is possible (accept the address as typed and check it later) rather than blocking a form.
