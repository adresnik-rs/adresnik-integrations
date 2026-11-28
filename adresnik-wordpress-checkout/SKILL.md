---
name: adresnik-wordpress-checkout
description: Set up Adresnik's WordPress plugin, which suggests official Serbian addresses in WooCommerce's checkout and fills the street, house number, and city. Use when a WordPress or WooCommerce shop that delivers in Serbia wants address autocomplete in its checkout, or when the plugin is installed and shows no suggestions. The plugin is in preparation and not yet available for download.
---

# Adresnik in a WooCommerce checkout

**Status: the plugin is in preparation.** It is not yet published in the WordPress plugin directory, and there is no download to point a user to. Do not invent a download address, and do not write a substitute plugin or checkout script and present it as Adresnik's. Tell the user that the plugin is coming, and describe what it will do and need (below). For a page that is not a WooCommerce checkout, the embeddable script is the way to add suggestions (skill `adresnik-website-autocomplete`, or https://adresnik.rs/add-to-site).

## What the plugin does

- Adds address suggestions to the street field of WooCommerce's checkout for customers in Serbia. The customer starts typing a street, chooses an address from the list, and the plugin fills the street with the house number and the city.
- Works for the billing and the shipping address; each can be switched off.
- Suggestions appear only while the country of the form is Serbia. For any other country the checkout stays as it is.
- Works in the classic checkout (the `[woocommerce_checkout]` shortcode) and in WooCommerce's own Checkout block. Checkout pages built by other plugins that replace WooCommerce's fields have not been tried.
- The city field gets the settlement's official name as the register gives it, for example `BEOGRAD (ZVEZDARA)`; the customer can change it. The second address line and the postcode are left to the customer.
- It only suggests: it does not validate the address or block the order, and the customer can always type an address that is not in the list. If the service cannot be reached or refuses a request, the street field stays an ordinary field.
- The list of suggestions names the data's source.
- No tracking, no cookies, nothing stored in the browser. The script that draws the list is bundled with the plugin and served from the shop's own site.

It needs WooCommerce; the versions of WordPress and PHP it requires are given with the release. Licence: GPL, version 2 or later.

## Setting it up (once it is published)

1. Install and activate the plugin. WooCommerce must be active.
2. Register at https://adresnik.rs and create a **public key** (it starts with `pk_`) in the account.
3. Add the shop's address, for example `https://shop.example`, to the key's list of websites. The plugin's settings page shows the exact address to add. A public key works only from the websites it lists.
4. In WordPress, open Settings, Adresnik, paste the public key, and save.
5. Open the checkout, choose Serbia as the country, and type a street.

Never paste a secret key (`sk_…`) into the plugin: the settings page refuses it, because everything a checkout page holds can be read by every visitor.

## Settings

Until the plugin is published its settings may still change. As prepared:

- **Public key.**
- **Billing address and shipping address:** suggestions for each can be switched off.
- **Script of the addresses:** by default it follows the site's language (Cyrillic on a Serbian site, since WordPress's Serbian is Cyrillic; Latin otherwise); Latin or Cyrillic can be chosen.

## When no suggestions appear

- The country of the form is Serbia.
- A public key is saved in Settings, Adresnik.
- The shop's address is on the key's list of websites in the Adresnik account, exactly as the settings page shows it (with `https://`, and with `www.` if the shop uses it).
- The browser's console: when the service refuses a request, the reason is written there, starting with `Adresnik:`.
- When the daily limit is reached, suggestions stop until the next day (midnight, Belgrade time). The checkout itself keeps working. Plans and limits: https://adresnik.rs/plans.

## What the shop should tell its customers

While a visitor types into the street field of the checkout and the form's country is Serbia, the visitor's browser sends the text typed so far in that field, from three characters on, to `https://adresnik.rs/v1/addresses/search`, with the shop's public key, the number of suggestions wanted, the label `widget` (which names the script, not the shop or the visitor), and, as browsers do for every such request, the shop's address and the visitor's IP address. No cookies are sent. Names, e-mail addresses, telephone numbers, the cart, the order, and other checkout fields are not sent. The shop should say so in its own privacy notice. The service's terms of use: https://adresnik.rs/terms; privacy policy: https://adresnik.rs/privacy.
