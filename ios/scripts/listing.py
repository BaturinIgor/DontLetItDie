#!/usr/bin/env python3
"""Puts the store texts (store/<locale>.md) into App Store Connect: name, subtitle, keywords, promotional text, description.

Changes only the version that is still being prepared and submits nothing. A text file serves the locales listed in SERVES.
Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY in the environment. With --dry it only checks the lengths.
"""
import glob, os, re, sys, time

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
BUNDLE = "com.baturin.dontletitdie"
API = "https://api.appstoreconnect.apple.com"
SITE = "https://dontletitdie.kevin-world.workers.dev"
SERVES = {"en-US": ["en-US", "en-GB", "en-AU", "en-CA"], "es-ES": ["es-ES", "es-MX"], "fr-FR": ["fr-FR", "fr-CA"]}
LIMITS = {"Name": 30, "Subtitle": 30, "Keywords": 100, "Promotional text": 170, "Description": 4000}


def texts(path):
    parts = re.split(r"^## (.+)$", open(path, encoding="utf-8").read(), flags=re.M)
    t = {parts[i].strip(): parts[i + 1].strip() for i in range(1, len(parts) - 1, 2)}
    for k, n in LIMITS.items(): assert 0 < len(t[k]) <= n, (path, k, len(t[k]))
    return t


def pem(raw):
    body = raw.replace("\\n", "\n").replace("\r", "")
    body = "".join(l.strip() for l in body.split("\n") if l.strip() and "PRIVATE KEY" not in l).replace(" ", "")
    return "-----BEGIN PRIVATE KEY-----\n" + "\n".join(body[i:i + 64] for i in range(0, len(body), 64)) + "\n-----END PRIVATE KEY-----\n"


def headers():
    import jwt
    now = int(time.time())
    t = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                   pem(os.environ["ASC_KEY"]), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})
    return {"Authorization": "Bearer " + t}


problems = []
def call(method, path, body=None, params=None):
    import requests
    r = requests.request(method, API + path, headers=headers(), json=body, params=params, timeout=60)
    if r.status_code >= 300:
        msg = f"{method} {path} -> {r.status_code} {r.text[:400]}"
        print("PROBLEM:", msg); problems.append(msg); return None
    return r.json() if r.text else {}


def put(kind, parent_kind, parent_name, parent, have, loc, attrs):
    if loc in have:
        ok = call("PATCH", f"/v1/{kind}/{have[loc]}", {"data": {"type": kind, "id": have[loc], "attributes": attrs}})
    else:
        ok = call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": dict(attrs, locale=loc),
                  "relationships": {parent_name: {"data": {"type": parent_kind, "id": parent}}}}})
    print(kind, loc, "ok" if ok is not None else "FAILED")


def main():
    pages = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "store", "*.md"))):
        name = os.path.basename(path)[:-3]
        if not re.fullmatch(r"[a-z]{2}(-[A-Z]{2})?", name): continue
        for loc in SERVES.get(name, [name]): pages[loc] = texts(path)
    print("locales", list(pages))
    if "--dry" in sys.argv: return
    app = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})["data"][0]["id"]
    infos = call("GET", f"/v1/apps/{app}/appInfos")["data"]
    info = next((i for i in infos if i["attributes"].get("appStoreState") != "READY_FOR_SALE"), infos[0])["id"]
    call("PATCH", f"/v1/appInfos/{info}", {"data": {"type": "appInfos", "id": info, "relationships": {
        "primaryCategory": {"data": {"type": "appCategories", "id": "ENTERTAINMENT"}}}}})
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appInfos/{info}/appInfoLocalizations", params={"limit": 50})["data"]}
    for loc, t in pages.items():
        put("appInfoLocalizations", "appInfos", "appInfo", info, have, loc,
            {"name": t["Name"], "subtitle": t["Subtitle"], "privacyPolicyUrl": SITE + "/privacy"})
    versions = call("GET", f"/v1/apps/{app}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 5})["data"]
    version = next(v for v in versions if v["attributes"]["appStoreState"] not in ("READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION"))
    vid = version["id"]; print("version", version["attributes"]["versionString"], version["attributes"]["appStoreState"])
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations", params={"limit": 50})["data"]}
    for loc, t in pages.items():
        put("appStoreVersionLocalizations", "appStoreVersions", "appStoreVersion", vid, have, loc,
            {"description": t["Description"], "keywords": t["Keywords"], "promotionalText": t["Promotional text"],
             "supportUrl": SITE + "/support", "marketingUrl": SITE})
    print(len(problems), "problems"); sys.exit(1 if problems else 0)


main()
