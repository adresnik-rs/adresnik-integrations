---
name: adresnik-api-server
description: Call the Adresnik API of official Serbian addresses from a server with a secret key - Search (suggestions), Verify (match one written address), Get address by identifier, Address at a location (nearest addresses to coordinates), and Place search (towns and municipalities) - and handle its errors, daily and per-second limits, retries, identifiers, and data attribution. Use when writing or reviewing backend code that calls adresnik.rs, cleaning or validating stored Serbian addresses, reverse geocoding in Serbia, or debugging a 401, 403, 429, or 503 answer from the service.
---

# Calling Adresnik from a server

Base address: `https://adresnik.rs`. The contract is the OpenAPI document at `https://adresnik.rs/v1/openapi.yaml` (interactive: https://adresnik.rs/docs); how to use the endpoints together is in the guide, https://adresnik.rs/guide. Read [endpoints.md](endpoints.md) for request and response shapes and [errors-and-limits.md](errors-and-limits.md) for every code the contract names and what to do about it. If those pages and this skill differ, the pages are right.

## The five endpoints

| Name | Request | Use it for |
|---|---|---|
| Search | `POST /v1/addresses/search` | suggestions for an address being typed |
| Verify | `POST /v1/addresses/verify` | matching one written address to the official one, with a stated match quality |
| Get | `GET /v1/addresses/{id}` | the whole official record of an address by the service's identifier |
| Address at a location | `POST /v1/addresses/nearby` | the official addresses nearest to a position |
| Place search | `POST /v1/places/search` | a settlement's, municipality's, or city's identifier from its name |

Plus `GET /v1/dataset` (no key): the release in use and the attribution its sources require. There is nothing else under `/v1`: no lists of streets or settlements, no boundaries, no postal codes.

## Rules that must hold

1. **Secret key, from the environment.** Send `Authorization: Bearer <key>` with a secret key (`sk_…`) read from an environment variable or a secret store (these skills use `ADRESNIK_SECRET_KEY`). Never write a key into code, a committed file, a log, or an error message, and never send it to a browser. Check that the file holding it locally (for example `.env`) is ignored by version control.
2. **No browser's `Origin` with a secret key.** A request with a secret key and an `Origin` header answers 403 `ORIGIN_NOT_ALLOWED`. A server that relays a browser's request must not pass the browser's `Origin` on. For calls straight from a page, use a public key and Search only (skill `adresnik-website-autocomplete`).
3. **Text and positions go in a JSON body of a `POST`, never in a URL.** A `GET` on Search, Verify, Address at a location, or Place search answers 405 `METHOD_NOT_ALLOWED` with `Allow: POST`. Only Get is a `GET`.
4. **JSON, `snake_case`, UTF-8.** Send `Content-Type: application/json`.
5. **Ignore what you do not know.** Within version 1, fields and enum values are added, never removed or renamed. Do not fail on an unknown field or value; give every `switch` on an enum a default branch.
6. **Act on an error's `code`, never on `message` or on the status alone.** Every error body is `{"code": …, "message": …, "request_id": …}`. `message` is for people and may be reworded. Log `request_id` (also in the `X-Request-Id` header of every response) and quote it when reporting a problem.
7. **Name the client:** `X-Client: <name>`, 1 to 40 letters, digits, dots, hyphens, or underscores (`X-Client: shop-backend`). It grants nothing; it tells your requests apart in the service's analysis.
8. **Validate before sending.** Every answer of an endpoint counts against the daily limit, 4xx included: check that a query has 2 to 200 characters and that `limit` is in range before the request. A `limit` out of range is refused, not adjusted.
9. **Official names are returned as the register spells them**, capitals included, in Cyrillic (`name`, `house_number`) and Latin (`name_latin`, `house_number_latin`). Do not "fix" their case in stored data. Verify's `parsed.*` values are normalized words of the input, not official text: never store them as the address.

## Which endpoint

- A person is typing and will choose from a list: **Search**. Send `settlement_id`, `municipality_id`, or `city_id` when the place is known, and `lat` with `lon` (both or neither) when the user's position is known and they agreed to share it.
- An address already exists as text (a stored record, a submitted form, an imported file) and nobody will choose: **Verify**. Then act on `match_quality` (below).
- You stored an `address_id` and need the full record (units, position, codes): **Get**.
- You have coordinates: **Address at a location**.
- Verify answered `AMBIGUOUS`, or a form has a "town" field: **Place search**, then send the chosen place's `id` back as `settlement_id` (`kind` `SETTLEMENT`), `municipality_id` (`MUNICIPALITY`), or `city_id` (`CITY`).

## Verify's match qualities

There is no confidence score or percentage, by design. `match_quality` is one of five values with checkable definitions:

| `match_quality` | Meaning | Do |
|---|---|---|
| `FULL` | one official address, written as it is, no rival | accept `address` |
| `APPROXIMATE` | one address and no equal rival, but something was assumed (a name written partly, another way, or with a mistake, or words not used) | accept `address`; flag for review if errors are costly |
| `STREET_ONLY` | one street, no address: no number written, no such number, or the number only with another letter (`house_number_match` says which) | keep `street`; ask for or check the number |
| `AMBIGUOUS` | several fit equally well, usually because the place is missing | ask which one (`alternatives`, best first, at most five), or send the place's identifier |
| `NOT_FOUND` | nothing fits closely enough; or, with `reason` `PLACE_WITHOUT_ADDRESSES`, the text names a place the register has no addresses for (for example in Kosovo and Metohija) | leave unmatched; with that reason, say that the register has no addresses there rather than asking the user to correct the text |

Never invent a score from these values, and never treat `APPROXIMATE` as `FULL` silently. The same request gives the same answer on the same release of the data. Floor, flat, and entrance written after the number are returned in `parsed.premises` and matched to nothing: the register has no flats, so keep them from your own record.

## Identifiers

- `id`, `address_id`, `street.id`, and the units' `id` are the service's own identifiers and stay the same across the register's updates. **Store these.**
- `rgz_address_code`, `rgz_street_code`, and `code` are the register's official identifiers, for matching with other data from RGZ.
- The register removes addresses now and then. A removed address answers 404 `ADDRESS_NOT_FOUND` on Get, exactly like an identifier that never existed. Treat that 404 as "look the address up again" (Verify with its stored text), not as a failure of the service.
- `dataset_id` in each answer names the release of the official data. A stored identifier stays valid when it changes.

## Errors, limits, and retries in short

Details: [errors-and-limits.md](errors-and-limits.md).

- **4xx: change the request; do not retry it unchanged.** The exception is 429.
- **429 `DAILY_LIMIT_REACHED`:** the account's daily limit (all keys of the account together; the day is the calendar day in Belgrade). `Retry-After` is the seconds until midnight there. Stop calling until then; retrying earlier changes nothing.
- **429 `RATE_LIMITED`:** the plan's limit per second or per minute. Wait `Retry-After` seconds (at least 1) and send the same request again. Spread bulk work (one request at a time or a few at once) rather than retrying in a tight loop.
- **503 `SERVICE_BUSY`:** the service is serving as many requests at once as it allows. `Retry-After: 1`. Wait a second and send it again; if it repeats, back off further (2, 4, 8 seconds).
- **Other 503 codes** (`AUTHENTICATION_UNAVAILABLE`, `LIMIT_CHECK_UNAVAILABLE`, `DATASET_NOT_AVAILABLE`, `SEARCH_NOT_AVAILABLE`) and **500 `INTERNAL_ERROR`:** the service's failure, not the request's or the key's. Retry with a back-off of seconds to minutes.
- **401 `AUTHENTICATION_REQUIRED`, 403 `ACCOUNT_BLOCKED`, `ORIGIN_NOT_ALLOWED`, `ENDPOINT_NOT_ALLOWED`:** the key's refusals. A retry does not change them; fix the key, the plan, or where the request comes from.
- **A plan may not include every endpoint** (https://adresnik.rs/plans). An endpoint the account's plan does not allow answers 403 `ENDPOINT_NOT_ALLOWED`. Before building on an endpoint, tell the user to check that their plan has it. Where the check is optional (verifying a submitted address, for example), treat that 403 as the service being unavailable: accept the address as typed rather than failing the user's work.
- When a limit applies, counted answers carry `RateLimit-Limit`, `RateLimit-Remaining`, and `RateLimit-Reset` (seconds until midnight in Belgrade). Read them rather than hard-coding a plan's numbers; ignore them on a 5xx.

## Attribution

The data comes from registers of the Republic Geodetic Authority of Serbia (RGZ). Their licences allow reuse, commercial too, and ask whoever shows the data to state the source with RGZ's name, the day the data was downloaded, the address from which it can be downloaded, and what was changed. If the application shows addresses or places from the service, add that statement near the data or on a page about sources.

`GET /v1/dataset` gives all four for the release in use: `dataset_id`, `downloaded_on`, `sources` (each with `publisher`, `register`, `licence`, `download_url`, `downloaded_on`), `changes` (English sentences), and `attribution` (one English sentence, ready to show). It needs no key (a key that is sent is still checked, so send none or a valid one) and is not counted against the key's daily limits. Read it on the server, once per release: read it again when the `dataset_id` in other answers changes, and do not call it with every request. A page on another website cannot read it from the browser.

## What the service records

Requests to Search and Verify are recorded to improve search: the release, any place identifier sent, how many results there were, and what came first. The text sent is recorded only while the service's administrator has switched text recording on for a debugging need, at most 7 days at a time. A position is never recorded. Do not send text you may not share with the service's operator, and tell your users if your terms require it. Privacy policy: https://adresnik.rs/privacy.

## Examples

Search and Verify in curl, Node, Python, and PHP, without dependencies, are in the `examples/server` folder of the repository these skills come from. The shape to copy:

```sh
curl -s -X POST "https://adresnik.rs/v1/addresses/verify" \
  -H "Authorization: Bearer $ADRESNIK_SECRET_KEY" \
  -H 'Content-Type: application/json' -H 'X-Client: my-backend' \
  -d '{"query":"Nemanjina 22, Beograd"}'
```

To try an endpoint by hand, https://adresnik.rs/docs accepts a secret key under **Authorize**: it is the one web page a secret key works from.
