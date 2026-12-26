#!/usr/bin/env python3
"""One-time check, not for main: whose reviewer contact is saved, and does the
reviewer's test login still work? Logs can be public, so it prints a letter for
the contact and yes or no for the login, never a name, address or password."""
import json
import os
from urllib import error, request

from apple_account import APP, fetch, token
from signing import private_key

URL = "https://letcgxbnblohhfyeuigz.supabase.co/auth/v1/"
KEY = "sb_publishable_eAeTViXIscberKyVhCQiWg_h3rivqwo"  # public: it is inside the app


def group(text: str) -> str:
    text = text.lower()
    for letter, words in (("A", ("abbas",)), ("B", ("osama", "ismail")), ("C", ("amr", "rezk", "rizk")), ("D", ("ahmed",))):
        if any(word in text for word in words):
            return letter
    return "E"


def call(path: str, body: dict, bearer: str = KEY) -> tuple[int, dict]:
    ask = request.Request(URL + path, json.dumps(body).encode(),
                          {"apikey": KEY, "Authorization": "Bearer " + bearer, "Content-Type": "application/json"})
    try:
        with request.urlopen(ask, timeout=30) as reply:
            text = reply.read()
            return reply.status, json.loads(text) if text else {}
    except error.HTTPError as failure:
        return failure.code, {}


bearer = token(private_key(os.environ["ASC_KEY_P8"]), os.environ["ASC_KEY_ID"].strip(), os.environ["ASC_ISSUER_ID"].strip())
app = fetch("apps", bearer, **{"filter[bundleId]": APP})[0]["data"][0]
version = next(v for v in fetch(f"apps/{app['id']}/appStoreVersions", bearer)[0]["data"]
               if v["attributes"]["versionString"] == "1.1.0")
review = fetch(f"appStoreVersions/{version['id']}/appStoreReviewDetail", bearer)[0]["data"]["attributes"]
email = review["contactEmail"]
print("contact name group:", group(review["contactFirstName"] + " " + review["contactLastName"]))
print("contact email group:", group(email.split("@")[0]), "| at onespace.live:", email.lower().endswith("@onespace.live"))
name = review["demoAccountName"].strip().lower()
print("test login is an Apple reviewer account:", name.startswith("apple.reviewer.") and name.endswith("@onespace.live"))
print("test login is a Google reviewer account:", name.startswith("play.reviewer.") and name.endswith("@onespace.live"))
print("notes name the other reviewer accounts:", [p in review["notes"].lower() for p in ("jordan", "riley", "solo")])
status, session = call("token?grant_type=password", {"email": name, "password": review["demoAccountPassword"]})
print("test login works:", status == 200)
if status == 200:
    print("signed out again:", call("logout?scope=local", {}, session["access_token"])[0] == 204)
