---
name: adresnik-address-form-patterns
description: Patterns for an address form backed by Adresnik - what to store when a suggestion is chosen, how to check the address on the server when the form is sent, and how to handle a street chosen without a house number, flats, postcodes, and addresses the register does not have. Use when designing or reviewing how a form, checkout, or database stores and validates Serbian addresses from Adresnik.
---

# Address forms with Adresnik

These patterns combine the embeddable script or Search (in the page, with a public key) with Verify and Get (on the server, with a secret key). The mechanics of each are in the skills `adresnik-website-autocomplete` and `adresnik-api-server`, and in the guide: https://adresnik.rs/guide.

## What to store

- **The address's identifier**, `address_id` of the chosen suggestion (`id` in an address record). It is the service's own identifier and stays the same across the register's updates. Store this; the text may be reformatted.
- **The text you show**, built from official values: the suggestion's `text` (Latin) or `text_cyrillic`, or the names in the address record. Official names are returned as the register spells them, capitals included; do not store Verify's `parsed.*` values, which are normalized words of the input, not official text.
- Optionally `rgz_address_code`, the register's own identifier, if you match with other data from RGZ.
- **Your own fields for what the register does not have:** flat, floor, and entrance (the register has no flats), and the postcode (the register has no postal codes).

A stored identifier may answer 404 `ADDRESS_NOT_FOUND` later: the register removes addresses now and then, and a removed one answers exactly like an identifier that never existed. Expect it occasionally, and verify the address's stored text again to find what replaced it.

## In the page: keep the identifier of the choice

With the embeddable script, the typed field fires `adresnik:select` with the chosen match in `event.detail`. Keep its `address_id` in a hidden field, and clear it when the visitor changes any field the script filled:

```js
const input = document.querySelector("#address");
const chosen = document.querySelector("#address-id"); // <input type="hidden" name="address_id">

input.addEventListener("adresnik:select", (event) => {
  chosen.value = event.detail.type === "ADDRESS" ? event.detail.address_id : "";
});
// The script's own fills fire input events that are not trusted; a person's typing is.
// With separate fields, listen on every field the script fills: street, number, settlement, municipality, city.
for (const field of [input /* , numberField, placeField, municipalityField, cityField */]) {
  field.addEventListener("input", (event) => {
    if (event.isTrusted) chosen.value = "";
  });
}
```

## A street chosen without a house number

A suggestion of `type` `STREET` has `address_id` null: the visitor chose a street and still owes the number.

- The embeddable script handles it in a single field: it writes the street's name, adds a space, and keeps the focus so that the visitor types the number and chooses again.
- If you call Search yourself: put the street's name back in the field, let the user add the number, and pass the street's `settlement.id` as `settlement_id` with the next requests, to keep later suggestions in that place.
- With a separate house number field, check on the server that street and number together are an address (below) before treating the address as official.

## On the server, when the form is sent

Never trust what the browser sends as official: a visitor can edit the text after choosing, or send any identifier. Check with the secret key, from the server:

1. **An `address_id` came with the form:** `GET /v1/addresses/{id}`. A 200 gives the whole official record. Compare it with what was submitted: if its street, house number, and settlement do not agree with the submitted ones (in the script the form uses, any letter case), ignore the identifier and go to step 2; if they agree, build the stored text from the record. A 404 `ADDRESS_NOT_FOUND` means the identifier is not an address of the current data: go to step 2.
2. **No identifier (the visitor typed the address in full, or chose only a street):** `POST /v1/addresses/verify` with the text as one line (street, number, place) and, if the form knows the place, `settlement_id`, `municipality_id`, or `city_id`. Then act on `match_quality`:

| `match_quality` | In a form |
|---|---|
| `FULL` | store `address.id` and the official text |
| `APPROXIMATE` | store `address.id`; consider showing the official form to the user to confirm |
| `STREET_ONLY` | the street is known (`street`), the number is missing or not in the register (`house_number_match` says which): ask, or accept as typed |
| `AMBIGUOUS` | ask which one, from `alternatives`, or ask for the town (Place search finds its identifier) |
| `NOT_FOUND` | accept as typed and mark it unverified; with `reason` `PLACE_WITHOUT_ADDRESSES`, the register has no addresses in that place, so do not ask the user to correct the text |

There is no confidence score; do not invent one from these values.

## Do not make the form depend on the service

- Let an address that is not matched through: mark it unverified rather than refusing it. The register has no addresses in Kosovo and Metohija and no flats, so "not found" is not always the user's mistake.
- When the service cannot be reached, answers 5xx, or the daily limit is reached (429 `DAILY_LIMIT_REACHED`), accept the address as typed and verify it later, from a queue.
- A plan may not include every endpoint (https://adresnik.rs/plans). If Verify or Get answers 403 `ENDPOINT_NOT_ALLOWED`, accept the address as typed, as when the service is unavailable; a retry does not change that answer.
- Each Verify and Get counts against the account's daily limit. Verify once when the form is sent, not on every change of a field.

## The user's position

If the page knows the user's position and they agreed to share it (browsers ask), Search can take `lat` and `lon` to put nearer suggestions first among those the text fits equally well, and Address at a location (`POST /v1/addresses/nearby`, from the server) gives the nearest official addresses to it. The service does not store the position. The embeddable script does not send a position.

## Attribution

A page that shows addresses from the service states the data's source. The embeddable script names the source under its suggestions; for anything you show yourself, see "Attribution" in the skill `adresnik-api-server` or in the guide.
