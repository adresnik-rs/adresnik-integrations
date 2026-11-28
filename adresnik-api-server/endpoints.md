# Adresnik endpoints: requests and answers

Written from the OpenAPI document, `https://adresnik.rs/v1/openapi.yaml`, which is the contract. Fields may be added within version 1; ignore those you do not know.

All requests: `Authorization: Bearer <secret key>`, and for a `POST`, `Content-Type: application/json`. All answers carry `X-Request-Id`. Queries may be in Cyrillic, in Latin with or without `č ć š ž đ`, in any case, with any punctuation.

## Shared shapes

**Unit** (a settlement, municipality, city, district, province, cadastral municipality): `{"id": 688, "code": "…", "name": "<Cyrillic>", "name_latin": "<Latin>"}`. `id` is the service's identifier; `code` is the official one, unique only among units of the same kind.

**SearchMatch** (an entry of Search's `suggestions` and of Verify's `alternatives`):

| Field | Type | Notes |
|---|---|---|
| `type` | `ADDRESS` or `STREET` | a street alone has no house number |
| `text`, `text_cyrillic` | string | one line for display: street, house number if any, settlement |
| `address_id` | integer or null | the service's identifier; null for a street |
| `rgz_address_code` | string or null | the register's identifier; null for a street |
| `house_number`, `house_number_latin` | string or null | official, Cyrillic and Latin; null for a street |
| `street` | object | `id`, `rgz_street_code`, `name`, `name_latin`, `type` (`STREET`, `HAMLET`, `SETTLEMENT`, `SQUARE`) |
| `settlement`, `municipality` | Unit | |
| `city` | Unit or null | null when the municipality is in no city |
| `location` | object or null | `latitude`, `longitude` (WGS 84), `corrected` (boolean); null for a street |
| `match` | enum | how the street's name matched: `EXACT`, `EXACT_ASCII`, `ALIAS`, `EQUIVALENT`, `PREFIX`, `ALIAS_PREFIX`, `TOKEN_PREFIX`, `LOOSE`, `FUZZY` |
| `house_match` | `EXACT`, `NUMBER_ONLY`, or null | `NUMBER_ONLY`: the number agrees and the letter does not; null for a street |

**Address** (Get's answer, Verify's `address`, and each result of Address at a location): `id`, `rgz_address_code`, `house_number`, `house_number_latin`, `street` (`id`, `rgz_street_code`, `name`, `name_latin`, `type`), `settlement`, `municipality`, `city` (or null), `district`, `province`, `statistical_regions` (`nstj1`, `nstj2`, `nstj3`, each `code`, `name`, `name_latin`; or null), `local_community` (`code`, `name`, `name_latin`; or null), `cadastral_municipality`, `parcel` (`number`, `part`; or null), `rgz_status` (string or null), `location` (`latitude`, `longitude`, `corrected`), `source_location` (`epsg`, `easting`, `northing`: the position exactly as published; EPSG 25834), `dataset_id`.

## Search: `POST /v1/addresses/search`

Request:

| Field | Type | Notes |
|---|---|---|
| `query` | string, required | 2 to 200 characters: the text typed so far |
| `limit` | integer | 1 to 20, default 10 |
| `settlement_id`, `municipality_id`, `city_id` | integer | limit the suggestions to that place; places sent together must all hold |
| `lat`, `lon` | number | WGS 84 degrees, both or neither; put the nearer first among suggestions the text fits equally well; not stored |

Answer 200: `{"suggestions": [SearchMatch, …], "dataset_id": 34}`. Best first; an empty list when nothing matches.

- Without a house number in the text, suggestions are streets (`type` `STREET`, `address_id` null). With a number that exists on a matching street, they are addresses.
- Without a place, the same street and number can exist in many towns; each suggestion says where it is. Send a place identifier when you know it.

Errors of its own (400): `INVALID_QUERY` (shorter than 2 or longer than 200 characters, or missing), `INVALID_LIMIT`, `INVALID_COORDINATES` (only one of `lat` and `lon`, or not on the globe), `INVALID_BODY` (absent, not JSON, or a field of the wrong type).

When calling Search for a person typing: wait for 2 characters and for a pause in typing (150 ms works well), and drop answers to earlier keystrokes (abort the previous request or ignore late answers).

## Verify: `POST /v1/addresses/verify`

Request: `query` (string, required, 2 to 200 characters: the address as written), and optionally `settlement_id`, `municipality_id`, `city_id` (the address is known to be there).

Answer 200:

| Field | Type | Notes |
|---|---|---|
| `match_quality` | `FULL`, `APPROXIMATE`, `STREET_ONLY`, `AMBIGUOUS`, `NOT_FOUND` | no percentage, no score |
| `reason` | `PLACE_WITHOUT_ADDRESSES` or null | which kind of `NOT_FOUND`; treat an unknown value as null |
| `street_match` | as `match` above, or null | how the street's name matched |
| `house_number_match` | `EXACT`, `OTHER_LETTER_ONLY`, `NOT_FOUND`, `NOT_GIVEN` | what became of the house number |
| `parsed` | object | how the text was read, in normalized form (not official values): `street`, `house_number`, `house_number_letter`, `house_number_extra`, `without_number`, `place`, `unmatched_words`, `premises` |
| `address` | Address or null | filled for `FULL` and `APPROXIMATE` |
| `street` | object or null | filled for `STREET_ONLY`: `id`, `rgz_street_code`, `name`, `name_latin`, `type`, `settlement`, `municipality`, `city` |
| `alternatives` | SearchMatch array | at most five, best first |
| `dataset_id` | integer | |

Errors of its own (400): `INVALID_QUERY`, `INVALID_BODY`.

Within a whole city of several municipalities (`city_id` of Beograd, for example), `AMBIGUOUS` is more likely than within one settlement or municipality, since a street name recurs in the city's settlements; ask for the settlement or the municipality then.

## Get: `GET /v1/addresses/{id}`

`id` is the service's identifier of the address (not the register's). Answer 200: an Address.

Errors of its own: 400 `INVALID_PARAMETER` (the identifier is not a whole number), 404 `ADDRESS_NOT_FOUND` (no address of the release in use has this identifier, removed ones included).

## Address at a location: `POST /v1/addresses/nearby`

Request:

| Field | Type | Notes |
|---|---|---|
| `lat`, `lon` | number, required | WGS 84 degrees |
| `radius` | number | metres, more than 0 and at most 1,000; default 100 |
| `limit` | integer | 1 to 10, default 1 |

Answer 200: `{"results": [{"distance_meters": 15.4, "address": Address}, …], "place": {"settlement": Unit or null, "municipality": Unit or null}, "radius_meters": 100.0, "dataset_id": 34}`.

- `results` is nearest first, and empty when no address is within the radius. That is an answer, not an error.
- `place` is the settlement and municipality whose official boundaries contain the position, whatever the radius. Either is null where no boundary covers the point (outside Serbia; settlements in Kosovo and Metohija).

Errors of its own (400): `MISSING_PARAMETER` (`lat` or `lon` absent or null), `INVALID_COORDINATES`, `INVALID_RADIUS`, `INVALID_LIMIT`, `INVALID_BODY`.

## Place search: `POST /v1/places/search`

Request: `query` (string, required, 2 to 200 characters: a name or its beginning), `limit` (integer, 1 to 20, default 10).

Answer 200: `{"places": [PlaceMatch, …], "dataset_id": 34}`, best first. A PlaceMatch:

| Field | Type | Notes |
|---|---|---|
| `kind` | `SETTLEMENT`, `MUNICIPALITY`, `CITY` | send `id` as `settlement_id`, `municipality_id`, or `city_id` accordingly |
| `id` | integer | the service's identifier of the unit |
| `code`, `name`, `name_latin` | string | official identifier and names |
| `municipality` | Unit or null | a settlement's municipality; show it, since many settlements share a name |
| `city` | Unit or null | the city the place belongs to (its `id` is a `city_id` too); null outside any city, and for a city |
| `district` | Unit or null | null for a city |
| `match` | `EXACT`, `EXACT_ASCII`, `PREFIX`, `TOKEN_PREFIX`, `FUZZY` | `FUZZY` only when nothing matched otherwise: show it as a guess ("Did you mean …?") |

A `CITY` is returned only for a city divided into two or more municipalities (Beograd, Niš, Požarevac, Vranje, Užice). Every other city is one municipality of the same name, returned as a `MUNICIPALITY`.

Errors of its own (400): `INVALID_QUERY`, `INVALID_LIMIT`, `INVALID_BODY`.

## The release and its attribution: `GET /v1/dataset`

No key needed. Answer 200:

```json
{
  "dataset_id": 34,
  "downloaded_on": "2026-11-20",
  "sources": [
    {"publisher": "Republički geodetski zavod", "register": "Adresni registar", "licence": "Srpska licenca za otvorene podatke",
     "download_url": "https://data.gov.rs/sr/datasets/adresni-registar/", "downloaded_on": "2026-11-20"}
  ],
  "changes": ["…"],
  "attribution": "…"
}
```

(Illustrative values; `sources` has an entry for each register in use.) The client may keep the answer for 5 minutes (`Cache-Control: max-age=300, private`). Each address that requests come from may read it 1,000 times a day, then 429 `DAILY_LIMIT_REACHED` with `Retry-After`.

## What the service does not have

- No postal codes: the register has none.
- No map, street geometry, or boundary in answers; addresses are points.
- No addresses in Kosovo and Metohija: the registers have its municipalities but no settlements, streets, or addresses there. Verify answers `NOT_FOUND` with `reason` `PLACE_WITHOUT_ADDRESSES` when the text names such a place; Address at a location returns no address there.
- No unofficial street names in answers: search finds a street by some former or colloquial names, but answers carry only the official name.
