#!/bin/sh
# Checks this folder's content: nothing private or secret in it, every skill's front matter, the examples' syntax.
# Run from anywhere: sh check.sh. Needs no network. Exit 0 when everything passes; a check that could not be run
# (no interpreter for an example) is named at the end and does not fail it.
# The patterns below are written with bracket expressions so that this file does not match itself.
set -u
cd "$(dirname "$0")" || exit 1
failed=0

fail() {
  echo "FAIL: $1" >&2
  failed=1
}

notes=''
note() {
  echo "NOTE: $1"
  notes="${notes}  - $1
"
}

forbid() { # forbid <description> <extended regular expression> [i for any letter case]
  if [ "${3:-}" = i ]; then
    found=$(grep -rnEi --exclude-dir=.git -e "$2" .)
  else
    found=$(grep -rnE --exclude-dir=.git -e "$2" .)
  fi
  status=$?
  if [ "${status}" -gt 1 ]; then
    fail "$1: the search itself failed (grep's exit status ${status})"
  elif [ -n "${found}" ]; then
    fail "$1"
    echo "${found}" | cut -c1-200 >&2
  fi
}

# A hash sign and a number, but not a colour in a style (after a colon, or before a semicolon; letters are no number).
forbid 'a reference to an issue (a hash sign and a number)' '(^ *|[^&:[:alnum:] ]|[^: ] +)[#][0-9]+([^;[:alnum:]]|$)'
forbid 'a reference to an issue (in words)'                 '(issu[e]s? +[#]?[0-9]|G[H]-[0-9]|ISSU[E]_[0-9])' i
forbid 'a reference to a decision record'                   'AD[R]-[0-9]' i
forbid 'the word that names the project'"'"'s proprietor'   'ow[n]er' i
forbid 'a loopback or wildcard address'                     '(1[2]7\.0\.0\.[0-9]|\[::[1]\]|0\.0\.0\.[0])'
forbid 'the development service'"'"'s address'              'localhos[t]:80[0-9][0-9]' i
forbid 'something that looks like an API key'               '[sp][k]_[A-Za-z0-9_-]{20,}'
forbid 'something that looks like a token of the website'   'd[tc]_[A-Za-z0-9_-]{20,}'
forbid 'a path that is not part of the public API'          '(/managemen[t]|/we[b]/v1)' i
forbid 'a path or name of the private project'              '(doc[s]/(api|adr|planning|development|data|operations|architecture|performance|search|website)|adapter[s]/public-rest|SHARED_RULE[S]|CLIENT_GUID[E]|/User[s]/)'

# An e-mail address, unless it is the service's own.
mails=$(grep -rnEo --exclude-dir=.git -e '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' .)
status=$?
if [ "${status}" -gt 1 ]; then
  fail "an e-mail address: the search itself failed (grep's exit status ${status})"
else
  mails=$(printf '%s\n' "${mails}" | grep -vi '@adresnik\.rs$')
  if [ -n "${mails}" ]; then
    fail 'an e-mail address that is not the service'"'"'s'
    echo "${mails}" | cut -c1-200 >&2
  fi
fi

# Further patterns from whoever runs the check (one extended regular expression per line, any letter case),
# for names that must not appear here and must not be written in this file either.
if [ -n "${ADRESNIK_CHECK_ALSO_FORBID:-}" ]; then
  extra=0
  while IFS= read -r pattern; do
    [ -n "${pattern}" ] || continue
    extra=$((extra + 1))
    forbid "a name given in ADRESNIK_CHECK_ALSO_FORBID (pattern ${extra})" "${pattern}" i
  done <<PATTERNS
${ADRESNIK_CHECK_ALSO_FORBID}
PATTERNS
  echo "further patterns checked: ${extra}"
fi

skills=0
for skill in */SKILL.md; do
  [ -f "${skill}" ] || continue
  skills=$((skills + 1))
  folder=$(dirname "${skill}")
  [ "$(sed -n 1p "${skill}")" = '---' ] || fail "${skill}: the first line is not ---"
  front=$(sed -n '2,/^---$/p' "${skill}")
  name=$(printf '%s\n' "${front}" | sed -n 's/^name:[[:space:]]*//p')
  description=$(printf '%s\n' "${front}" | sed -n 's/^description:[[:space:]]*//p')
  [ "${name}" = "${folder}" ] || fail "${skill}: name is '${name}', not the folder's name"
  [ -n "${description}" ] || fail "${skill}: no description"
  [ "${#description}" -le 1024 ] || fail "${skill}: the description is longer than 1024 characters"
  printf '%s\n' "${front}" | grep -q '^---$' || fail "${skill}: the front matter is not closed"
  grep -q "${folder}/SKILL.md" README.md || fail "README.md does not list ${folder}"
done
[ "${skills}" -gt 0 ] || fail 'no skill found'
echo "skills checked: ${skills}"

for file in examples/html-*/index.html; do
  grep -q 'src="https://adresnik.rs/widget/v1/adresnik.js"' "${file}" || fail "${file}: does not load the script from the service"
  grep -q 'data-key="pk_…"' "${file}" || fail "${file}: data-key is not the placeholder"
done

if command -v node >/dev/null 2>&1; then
  for file in examples/server/*.mjs; do node --check "${file}" || fail "${file}: node --check"; done
  echo 'node --check: done'
else
  note 'node not found: the Node example was NOT syntax-checked'
fi
if command -v python3 >/dev/null 2>&1; then
  for file in examples/server/*.py; do
    python3 -c 'import sys; compile(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1], "exec")' "${file}" || fail "${file}: does not compile"
  done
  echo 'python compile: done'
else
  note 'python3 not found: the Python example was NOT syntax-checked'
fi
for file in examples/server/*.sh check.sh; do sh -n "${file}" || fail "${file}: sh -n"; done
echo 'sh -n: done'
php_image='wordpress:cli-2.12.0-php8.3'
if command -v php >/dev/null 2>&1; then
  for file in examples/server/*.php; do php -l "${file}" >/dev/null || fail "${file}: php -l"; done
  echo 'php -l: done'
elif command -v docker >/dev/null 2>&1 && docker image inspect "${php_image}" >/dev/null 2>&1; then
  for file in examples/server/*.php; do
    docker run --rm --network none -v "$(pwd)/examples/server:/examples:ro" --entrypoint php "${php_image}" -l "/examples/$(basename "${file}")" >/dev/null \
      || fail "${file}: php -l"
  done
  echo "php -l (in ${php_image}): done"
else
  note "php not found, and no local image ${php_image}: the PHP example was NOT syntax-checked"
fi

if [ "${failed}" -eq 0 ]; then
  if [ -n "${notes}" ]; then
    echo 'OK, but not everything was checked:'
    printf '%s' "${notes}"
  else
    echo 'OK'
  fi
else
  exit 1
fi
