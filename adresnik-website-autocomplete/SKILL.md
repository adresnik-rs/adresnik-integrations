---
name: adresnik-website-autocomplete
description: Add official Serbian address suggestions (autocomplete) to an input field of a web page with Adresnik's embeddable script and a public key. Use when a website, form, or checkout page needs address suggestions as the visitor types, when filling separate street, house number, and town fields from a chosen address, or when the script is on a page and shows no suggestions.
---

# Adresnik address suggestions in a web page

Adresnik's embeddable script turns an ordinary text field into one that suggests official Serbian addresses. It needs a **public key** (`pk_…`) whose list of websites includes the page's website. Details and a live preview: https://adresnik.rs/add-to-site.

## Rules that must hold

1. **Only a public key (`pk_…`) goes in a page.** Never a secret key (`sk_…`): the script refuses anything that does not start with `pk_`, and the service refuses a secret key sent from a browser (403 `ORIGIN_NOT_ALLOWED`).
2. **The page's website must be on the key's list of websites**, exactly as the browser sends it: scheme, host, and port, no path (`https://shop.example.rs`; `https://example.rs` and `https://www.example.rs` are two websites; `http://localhost:3000` for development). No wildcards; at most 10 websites per key. Tell the user to add it on the Keys page of their Adresnik account; you cannot do it for them.
3. **A page opened from a file does not work**: the browser then sends no website address the key can list, and the page cannot even read the refusal. Serve it over HTTP, also in development.
4. **Leave the source line.** The list of suggestions ends with a small line naming the data's source (RGZ). It is the attribution the data's licence asks for. Do not hide or remove it with CSS or code.
5. Load the script from `https://adresnik.rs/widget/v1/adresnik.js`. Do not paste a copy of its code into the page's own bundle unless the user asks; a copy served from elsewhere must be given the service's address (see "From code").

## One field

```html
<input id="address" autocomplete="off">
<script src="https://adresnik.rs/widget/v1/adresnik.js" data-key="pk_…" data-input="#address" async></script>
```

`data-input` is a CSS selector of the field. On a choice the field gets the suggestion's text on one line, such as `GRAMŠIJEVA 4A, BEOGRAD (NOVI BEOGRAD)`. Use one script tag per field that needs suggestions.

## Separate fields

Optional attributes, each a CSS selector of a field to fill when a suggestion is chosen:

| Attribute | Filled with |
|---|---|
| `data-street` | the street's official name |
| `data-house-number` | the house number (empty for a street alone) |
| `data-settlement` | the settlement's official name, for example `BEOGRAD (ZVEZDARA)` |
| `data-municipality` | the municipality's official name |
| `data-city` | the city's official name, or the municipality's when the municipality is in no city |

```html
<input id="street" autocomplete="off"> <input id="number"> <input id="place">
<script src="https://adresnik.rs/widget/v1/adresnik.js" data-key="pk_…"
        data-input="#street" data-street="#street" data-house-number="#number" data-settlement="#place" async></script>
```

What the typed field itself receives:

- none of `data-street`, `data-house-number`, and `data-settlement` is set: the whole suggestion on one line (`data-municipality` and `data-city` alone do not change that);
- `data-street` names the typed field and `data-house-number` is set: the street's name alone;
- `data-street` names the typed field and there is no `data-house-number`: the street's name and the number;
- one of those three is set but `data-street` names another field (or none): the street's name and the number in the typed field, and the street's name in the `data-street` field.

The script fills fields through their own value setter and fires `input` and `change` on them, so frameworks that track field values see the change.

## Other attributes

- `data-language`: `sr-Latn` (default), `sr-Cyrl`, or `en`. It sets the script's own texts and the script of the suggestions and filled values (Cyrillic for `sr-Cyrl`, Latin otherwise).
- `data-limit`: suggestions shown, 1 to 10 (default 6).

## The event

The typed field fires `adresnik:select` (it bubbles) with the chosen match of `POST /v1/addresses/search` in `event.detail`:

```js
document.querySelector("#address").addEventListener("adresnik:select", (event) => {
  const match = event.detail;
  // match.type is "ADDRESS" or "STREET"; match.address_id is null for a street alone.
  // Also: text, text_cyrillic, house_number, house_number_latin, street, settlement, municipality, city, location.
});
```

A suggestion of `type` `STREET` is a street without a house number: `address_id` is `null`. When there is no house number field, the script then adds a space after the street's name and keeps the focus in the field, so that the visitor goes on to type the number. Keep `address_id` when it is present: it is the stable identifier of the address (see the skill `adresnik-address-form-patterns` if it is installed).

## From code

For fields created after the page loads (a single-page application, a dialog), load the script once without `data-input` and attach yourself:

```js
const attached = Adresnik.attach(input, {
  key: "pk_…",
  language: "en",
  limit: 6,
  fields: { street: "#street", houseNumber: "#number", settlement: "#place", municipality: "#municipality", city: "#city" },
});
// attached is { close, destroy }, or null when it did not attach (no field, no public key, already attached).
// Call attached.destroy() when the field is removed: it removes the list and the field's listeners.
```

`input` and each of `fields` may be an element or a CSS selector. One more option, `origin`, names the service's address (`https://adresnik.rs`) when the script is not loaded from it.

## What the script does and sends

- It asks for suggestions from 3 characters on, 300 ms after the last key, and sends nothing for a text longer than 200 characters.
- It sends the text typed into that field to the service it was loaded from (`POST /v1/addresses/search`), with the public key, the number of suggestions wanted, and the label `widget` in `X-Client`; as with any browser request, the page's origin goes with it. No cookies, and nothing else from the page. It stores nothing in the browser.
- Every request counts against the daily limit of the key's account: about one request per pause in typing.
- When the service refuses or cannot be reached, the field stays an ordinary field: the visitor can always type the address in full. Never make the form depend on a suggestion being chosen.

If the page has a privacy notice, say there that what visitors type into the address field is sent to Adresnik. The service's privacy policy: https://adresnik.rs/privacy.

## When no suggestions appear

Open the browser's console: the script writes the reason there, starting with `Adresnik:`.

| Console message or symptom | Cause | Fix |
|---|---|---|
| `a public key (pk_…) is needed` | `data-key` is missing or is not a public key | use the public key; never a secret one |
| `no field matches …` | `data-input` selects nothing | correct the selector; for fields created later, attach from code |
| `suggestions are off (ORIGIN_NOT_ALLOWED…)` | the page's website is not on the key's list (while another active key does list it) | add the exact website to the key |
| `suggestions are off (AUTHENTICATION_REQUIRED…)` | the key is mistyped or revoked | check the key |
| `suggestions are off (ENDPOINT_NOT_ALLOWED…)` | the account's plan does not allow Search | see https://adresnik.rs/plans |
| `suggestions are off (DAILY_LIMIT_REACHED…)` | the account's daily limit is reached | suggestions return after midnight, Belgrade time; a higher plan raises the limit |
| `the service could not be reached, or refused without an answer this page may read` | usually: no active key lists this website at all, or the page is opened from a file (the page then cannot read the refusal); also a busy moment or no network | add the exact website to the key; serve the page over HTTP; the Network tab of the developer tools shows the status |

After a 401, a 403, or `DAILY_LIMIT_REACHED`, and after three requests in a row without a readable answer, the script stops asking until the page is loaded again. So after fixing the key or its websites, reload the page.

Not tried, read from the script's code: on a page with a Content Security Policy, the policy has to allow the script and its requests (`script-src` and `connect-src` with `https://adresnik.rs`), and the script adds one `<style>` element for its list, so under a policy that forbids inline styles the list will not display properly. Check in the browser's console for policy violations.
