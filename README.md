# Adresnik skills for coding assistants

[Adresnik](https://adresnik.rs) is an API of official Serbian addresses: suggestions while an address is typed, verification of addresses already written, lookup by identifier, the addresses nearest to a position, and search of towns and municipalities.

This repository holds **skills**: short, precise instructions that an AI coding assistant reads before it adds Adresnik to a website or an application, so that it uses the right endpoint, the right kind of key, and handles errors and limits as the service expects. It also holds small **examples** to copy from.

The skills are written from the service's public documentation only: the [guide for client developers](https://adresnik.rs/guide), the [API reference](https://adresnik.rs/docs) (OpenAPI document: `https://adresnik.rs/v1/openapi.yaml`), and the embeddable script described on the ["Add to your site" page](https://adresnik.rs/add-to-site). The service's page for developers, with all of these, is [adresnik.rs/developers](https://adresnik.rs/developers). Where a skill and those pages differ, the pages are right; please report it.

## Skills

| Skill | Use it when |
|---|---|
| [adresnik-website-autocomplete](adresnik-website-autocomplete/SKILL.md) | adding address suggestions to a field of a web page with the embeddable script and a public key |
| [adresnik-api-server](adresnik-api-server/SKILL.md) | calling Search, Verify, Get, Address at a location, or Place search from a server with a secret key; handling errors, limits, and attribution |
| [adresnik-address-form-patterns](adresnik-address-form-patterns/SKILL.md) | deciding what to store from a chosen address and how to check an address when a form is sent |
| [adresnik-wordpress-checkout](adresnik-wordpress-checkout/SKILL.md) | a WooCommerce shop wants suggestions in its checkout (the plugin is in preparation) |

[AGENTS.md](AGENTS.md) summarises the same rules in one file, for assistants that read that file instead of skills.

## Installing a skill

A skill is a folder with a `SKILL.md` file (YAML front matter with `name` and `description`, then instructions) and, for some, reference files beside it.

- **Claude Code:** copy the skill's folder into your project's `.claude/skills/` (or `~/.claude/skills/` for every project). The assistant loads a skill when its description matches the task.
- **Other assistants that read Agent Skills:** copy the folder into the directory your assistant reads skills from.
- **Assistants that read `AGENTS.md`:** copy [AGENTS.md](AGENTS.md) into your project, or paste its content into your project's own `AGENTS.md`.

Copy only the skills you need. Keep each folder whole: `adresnik-api-server` refers to the files beside its `SKILL.md`.

## Keys

Register at [adresnik.rs](https://adresnik.rs) and create keys on the Keys page of your account. The plans and their limits are on the [Plans page](https://adresnik.rs/plans).

- A **public key** (`pk_…`) is for web pages. It calls Search only, and only from the websites you list for it (scheme, host, and port, for example `https://shop.example.rs`).
- A **secret key** (`sk_…`) is for servers only. It calls every endpoint your plan allows. Never put it in a web page or a repository; read it from the environment.

Nothing in this repository contains a key. The examples read `ADRESNIK_SECRET_KEY` from the environment, and the HTML examples have the placeholder `pk_…`.

## Examples

| Example | What it shows |
|---|---|
| [examples/html-one-field](examples/html-one-field/index.html) | one address field with suggestions, and the chosen address's identifier kept in a hidden field |
| [examples/html-separate-fields](examples/html-separate-fields/index.html) | street, house number, settlement, municipality, and city as separate fields |
| [examples/server/adresnik.sh](examples/server/adresnik.sh) | Search and Verify with curl |
| [examples/server/adresnik.mjs](examples/server/adresnik.mjs) | Search and Verify with Node (built-in `fetch`) |
| [examples/server/adresnik.py](examples/server/adresnik.py) | Search and Verify with Python (`urllib`) |
| [examples/server/adresnik.php](examples/server/adresnik.php) | Search and Verify with PHP (curl extension) |

The server examples have no dependencies. Each reads the key from `ADRESNIK_SECRET_KEY` and, on any answer but 200, reports the error's `code`.

## The data and its attribution

The addresses and places come from registers of the Republic Geodetic Authority of Serbia (Republički geodetski zavod, RGZ): the Address Register, published on the Open Data Portal of the Republic of Serbia under the Serbian Open Data Licence, and the Register of Spatial Units and the NSTJ statistical units, which RGZ publishes under its free licence for open data. Both licences allow reuse, commercial too, and ask whoever shows the data to state four things: the source, with RGZ's name; the day the data was downloaded; the address from which it can be downloaded; and what was changed.

If your application shows addresses or places from Adresnik, state them near the data or on a page about your sources. `GET https://adresnik.rs/v1/dataset` (no key needed) gives all four for the release the service is answering from, with a ready sentence. The embeddable script shows a line naming the source under its suggestions; leave it there. This is a summary of the licences, not legal advice. See [adresnik.rs/data](https://adresnik.rs/data).

## Checking this repository

`sh check.sh` checks that every skill has its front matter, that nothing here names a key or anything private, and the syntax of the examples.

## Licence

MIT, see [LICENSE](LICENSE). The embeddable script is also MIT; it is served from `https://adresnik.rs/widget/v1/adresnik.js` and is not copied here.
