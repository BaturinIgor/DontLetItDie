#!/usr/bin/env python3
"""Registers the app's bundle identifiers in the Apple developer account and turns on push notifications.

Safe to run again: an identifier that exists is left alone. Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_PRIVATE_KEY
in the environment (an App Store Connect API key). Prints no secrets.
"""
import json, os, sys, time, urllib.error, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com/v1/"
IDS = [("com.baturin.dontletitdie", "Dont Let It Die", ["PUSH_NOTIFICATIONS"]), ("com.baturin.dontletitdie.widgets", "Dont Let It Die Widgets", [])]



def pem(raw):
    """The key as pasted into the secret: with or without its BEGIN/END lines, with real or escaped line breaks."""
    body = raw.replace("\\n", "\n").replace("\r", "")
    body = "".join(l.strip() for l in body.split("\n") if l.strip() and "PRIVATE KEY" not in l).replace(" ", "")
    print(f"key: {len(body)} characters of base64, header {'present' if 'BEGIN' in raw else 'missing'}")
    return "-----BEGIN PRIVATE KEY-----\n" + "\n".join(body[i:i + 64] for i in range(0, len(body), 64)) + "\n-----END PRIVATE KEY-----\n"


token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                   pem(os.environ["ASC_PRIVATE_KEY"]), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


failed = False
for identifier, name, capabilities in IDS:
    status, found = call("GET", f"bundleIds?filter[identifier]={identifier}&limit=200")
    if status != 200:
        print(f"::error::Could not list identifiers ({status}): {[e.get('detail') for e in found.get('errors', [])]}")
        sys.exit(1)
    match = [b for b in found["data"] if b["attributes"]["identifier"] == identifier]
    if match:
        bundle = match[0]["id"]
        print(f"{identifier}: already registered")
    else:
        status, made = call("POST", "bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": identifier, "name": name, "platform": "IOS"}}})
        if status != 201:
            print(f"::error::{identifier}: not registered ({status}): {[e.get('detail') for e in made.get('errors', [])]}")
            failed = True
            continue
        bundle = made["data"]["id"]
        print(f"{identifier}: registered")
    for capability in capabilities:
        status, out = call("POST", "bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": capability},
                                                                     "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle}}}}})
        if status in (200, 201, 409):
            print(f"{identifier}: {capability} is on")
        else:
            print(f"::error::{identifier}: {capability} not enabled ({status}): {[e.get('detail') for e in out.get('errors', [])]}")
            failed = True
sys.exit(1 if failed else 0)
