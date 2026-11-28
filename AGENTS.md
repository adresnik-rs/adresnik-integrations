# Adresnik: rules for coding assistants

Adresnik (https://adresnik.rs) is an API of official Serbian addresses. Follow these rules when adding it to a website or an application. The contract is the OpenAPI document (`https://adresnik.rs/v1/openapi.yaml`, interactive at https://adresnik.rs/docs); the guide is https://adresnik.rs/guide; the embeddable script is described at https://adresnik.rs/add-to-site; the page for developers is https://adresnik.rs/developers. The same rules, in more detail, are in the skills beside this file: [website autocomplete](adresnik-website-autocomplete/SKILL.md), [server calls](adresnik-api-server/SKILL.md) with its [endpoints](adresnik-api-server/endpoints.md) and [errors and limits](adresnik-api-server/errors-and-limits.md), [form patterns](adresnik-address-form-patterns/SKILL.md), and [WordPress checkout](adresnik-wordpress-checkout/SKILL.md).

## Keys

- A **public key** (`pk_…`) is for web pages: it calls Search only, and only from the websites listed for it (scheme, host, port; no wildcards; `https://example.rs` and `https://www.example.rs` are two websites). The user lists them on the Keys page of their Adresnik account.
- A **secret key** (`sk_…`) is for servers only. Read it from the environment (`ADRESNIK_SECRET_KEY`). Never put it in a page, a committed file, a log, or an error message. A secret key sent with a browser's `Origin` is refused (403 `ORIGIN_NOT_ALLOWED`), so a server that relays a browser's request must not pass `Origin` on.
- Send a key as `Authorization: Bearer <key>`.

## In a web page

```html
<input id="address" autocomplete="off">
<script src="https://adresnik.rs/widget/v1/adresnik.js" data-key="pk_…" data-input="#address" async></script>
```

- Optional attributes, each a CSS selector of a field to fill on a choice: `data-street`, `data-house-number`, `data-settlement`, `data-municipality`, `data-city`. Also `data-language` (`sr-Latn` default, `sr-Cyrl`, `en`) and `data-limit` (1 to 10, default 6).
- The field fires `adresnik:select` (bubbling) with the chosen Search match in `event.detail`; keep its `address_id` (null for a street chosen without a number).
- From code: `Adresnik.attach(input, { key, language, limit, fields: { street, houseNumber, settlement, municipality, city } })` returns `{ close, destroy }` or null.
- The page must be served over HTTP from a website on the key's list; a page opened from a file is refused.
- Leave the line naming the data's source under the suggestions: it is the attribution the data's licence asks for.
- The field must stay usable without suggestions; never make a form depend on a choice. Reasons for missing suggestions are in the browser's console, starting with `Adresnik:` (usually: the website is not on the key's list, or the daily limit is reached).

## From a server

| Name | Request | Body |
|---|---|---|
| Search | `POST /v1/addresses/search` | `query` (2 to 200 characters), optional `limit` (1 to 20, default 10), `settlement_id`, `municipality_id`, `city_id`, `lat` with `lon` |
| Verify | `POST /v1/addresses/verify` | `query`, optional `settlement_id`, `municipality_id`, `city_id` |
| Get | `GET /v1/addresses/{id}` | none |
| Address at a location | `POST /v1/addresses/nearby` | `lat`, `lon`, optional `radius` (metres, above 0, at most 1,000, default 100), `limit` (1 to 10, default 1) |
| Place search | `POST /v1/places/search` | `query`, optional `limit` (1 to 20, default 10) |

- Text and positions go in a JSON body of a `POST`, never in a URL. JSON, `snake_case`, UTF-8.
- Ignore fields and enum values you do not know: within version 1 they are added, never removed or renamed.
- Verify's `match_quality` is `FULL` (accept `address`), `APPROXIMATE` (accept, flag for review if errors are costly), `STREET_ONLY` (keep `street`, ask for the number), `AMBIGUOUS` (ask which of `alternatives`, or send a place identifier), or `NOT_FOUND` (leave unmatched; with `reason` `PLACE_WITHOUT_ADDRESSES` the register has no addresses in that place). There is no confidence score; do not invent one.
- Store `address_id` / `id` (the service's stable identifiers). A removed address answers 404 `ADDRESS_NOT_FOUND`: verify its text again.
- Name the client in `X-Client` (1 to 40 letters, digits, dots, hyphens, underscores).
- Validate input before sending: every answer of an endpoint, 4xx included, counts against the daily limit.

## Errors and limits

Every error body is `{"code", "message", "request_id"}`. Act on `code`; log `request_id`.

- 4xx: change the request, do not retry unchanged, except 429.
- 429 `DAILY_LIMIT_REACHED`: stop until `Retry-After` seconds have passed (midnight in Belgrade). 429 `RATE_LIMITED`: wait `Retry-After` seconds (at least 1) and send again; spread bulk work.
- 503 `SERVICE_BUSY`: wait 1 second (`Retry-After: 1`) and send again, then back off (2, 4, 8 seconds). Other 503 codes (`AUTHENTICATION_UNAVAILABLE`, `LIMIT_CHECK_UNAVAILABLE`, `DATASET_NOT_AVAILABLE`, `SEARCH_NOT_AVAILABLE`) and 500: retry with a back-off; they never mean the key is wrong or a limit is reached.
- 401 `AUTHENTICATION_REQUIRED`, 403 `ACCOUNT_BLOCKED`, `ORIGIN_NOT_ALLOWED`, `ENDPOINT_NOT_ALLOWED`: the key's refusals; a retry does not change them.
- A plan may not include every endpoint (https://adresnik.rs/plans): an endpoint outside it answers 403 `ENDPOINT_NOT_ALLOWED`. Where the call is an optional check (verifying a submitted address), accept the address as typed, as when the service is unavailable.
- Counted answers of a plan with limits carry `RateLimit-Limit`, `RateLimit-Remaining`, `RateLimit-Reset`; read them instead of hard-coding numbers.

## Attribution

The data comes from registers of the Republic Geodetic Authority of Serbia (RGZ), whose licences ask whoever shows it to state the source with RGZ's name, the day it was downloaded, the address from which it can be downloaded, and what was changed. `GET /v1/dataset` (no key; read it on the server, once per release of the data) gives all four and a ready sentence in `attribution`.

## WordPress

A plugin for WooCommerce's checkout is in preparation and not yet available for download. Do not invent a download address or a substitute.
