"""Search and Verify from a server with Python 3 (urllib, no dependencies).

    export ADRESNIK_SECRET_KEY=sk_…        (from the environment, never from the code or the repository)
    python3 adresnik.py search "Gramšijeva 4a, Novi Beograd"
    python3 adresnik.py verify "Nemanjina 22, Beograd"

ADRESNIK_BASE_URL names another address of the service for testing; ADRESNIK_CLIENT the X-Client label.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.request

BASE = os.environ.get("ADRESNIK_BASE_URL", "https://adresnik.rs").rstrip("/")
KEY = os.environ.get("ADRESNIK_SECRET_KEY", "")
CLIENT = os.environ.get("ADRESNIK_CLIENT", "skills-example")


class AdresnikError(Exception):
    def __init__(self, status, body, retry_after):
        self.status = status
        self.code = body.get("code")
        self.request_id = body.get("request_id")
        self.retry_after = retry_after
        super().__init__(
            "%s: %s (request %s)" % (self.code or "HTTP %d" % status, body.get("message", ""), self.request_id or "unknown")
        )


class Unreachable(Exception):
    """No usable answer at all: nothing to read a code from. The same request may work later."""


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """A redirect is not followed, so that the key never goes to another address."""

    def redirect_request(self, *args, **kwargs):
        return None


OPENER = urllib.request.build_opener(NoRedirect)


def seconds(value):
    """Retry-After as whole seconds, or None when it is absent or not a number."""
    try:
        return int(value) if int(value) > 0 else None
    except (TypeError, ValueError):
        return None


def post(path, body, attempt=1):
    headers = {"Content-Type": "application/json", "Accept": "application/json", "X-Client": CLIENT}
    if KEY:
        headers["Authorization"] = "Bearer " + KEY
    request = urllib.request.Request(BASE + path, data=json.dumps(body).encode("utf-8"), headers=headers, method="POST")
    try:
        with OPENER.open(request, timeout=10) as response:
            try:
                return json.load(response)
            except ValueError:
                raise Unreachable("the answer (HTTP 200) is not JSON") from None
    except urllib.error.HTTPError as error:
        try:
            answer = json.load(error)
        except ValueError:
            answer = {}
        if not isinstance(answer, dict):
            answer = {}
        retry_after = seconds(error.headers.get("Retry-After"))
        # Act on the code, not the status. These two succeed unchanged after a short wait; try once more.
        if answer.get("code") in ("RATE_LIMITED", "SERVICE_BUSY") and attempt == 1:
            time.sleep(retry_after or 1)
            return post(path, body, 2)
        raise AdresnikError(error.code, answer, retry_after) from None
    except (urllib.error.URLError, TimeoutError, OSError):
        raise Unreachable("the service could not be reached, or did not answer within 10 seconds") from None


def search(text):
    suggestions = post("/v1/addresses/search", {"query": text, "limit": 5})["suggestions"]
    for s in suggestions:
        # A street alone has address_id null.
        print("%s\t%s\t%s" % (s["type"], s["address_id"] if s["address_id"] is not None else "-", s["text"]))
    if not suggestions:
        print("no suggestions")


def verify(text):
    result = post("/v1/addresses/verify", {"query": text})
    quality = result["match_quality"]
    if quality == "FULL":
        print("accept: address %d, RGZ code %s" % (result["address"]["id"], result["address"]["rgz_address_code"]))
    elif quality == "APPROXIMATE":
        print("accept, flag for review: address %d" % result["address"]["id"])
    elif quality == "STREET_ONLY":
        street = result["street"]
        print("keep the street %d (%s), ask for the number: %s" % (street["id"], street["name_latin"], result["house_number_match"]))
    elif quality == "AMBIGUOUS":
        print("ask which one:")
        for alternative in result["alternatives"]:
            print("  " + alternative["text"])
    elif result.get("reason") == "PLACE_WITHOUT_ADDRESSES":
        print("leave unmatched: the register has no addresses there")
    else:  # NOT_FOUND, and any value added later
        print("leave unmatched (%s)" % quality)


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ("search", "verify"):
        print('usage: python3 adresnik.py search|verify "<address text>"', file=sys.stderr)
        sys.exit(2)
    text = sys.argv[2].strip()
    # Checked here, before sending: a refused request (400 INVALID_QUERY) counts against the daily limit too.
    if not 2 <= len(text) <= 200:
        print("the text must have 2 to 200 characters; nothing was sent", file=sys.stderr)
        sys.exit(2)
    if not KEY:
        print("ADRESNIK_SECRET_KEY is not set: sending no key (the service answers 401 AUTHENTICATION_REQUIRED).", file=sys.stderr)
    try:
        (search if sys.argv[1] == "search" else verify)(text)
    except Unreachable as error:
        sys.exit("%s; try again later" % error)
    except AdresnikError as error:
        print(error, file=sys.stderr)
        if error.code == "DAILY_LIMIT_REACHED":
            print("the daily limit starts again in %s seconds (midnight in Belgrade)" % error.retry_after, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
