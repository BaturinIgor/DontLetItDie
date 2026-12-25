#!/usr/bin/env python3
"""Creates the app's seven consumable purchases in App Store Connect. Safe to run again: what exists is left alone.

Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY in the environment. Prices are set in US dollars, with Apple's own
equivalents everywhere else. Nothing here submits anything for review.
"""
import os, sys, time, jwt, requests

BUNDLE = "com.baturin.dontletitdie"
BASE = "USA"
API = "https://api.appstoreconnect.apple.com"
REVIVE = "Brings the creature back to life for everyone."
ITEMS = [
    dict(id="revive.1", ref="Revive 1", price="0.99", name="Bring it back", desc=REVIVE),
    dict(id="revive.2", ref="Revive 2", price="1.99", name="Bring it back again", desc=REVIVE),
    dict(id="revive.3", ref="Revive 3", price="4.99", name="Bring it back, third time", desc=REVIVE),
    dict(id="revive.4", ref="Revive 4", price="9.99", name="Bring it back, last chance", desc=REVIVE),
    dict(id="name.1", ref="Name a creature", price="2.99", name="Name a future creature", desc="Your name joins the queue for a creature."),
    dict(id="outfit.1", ref="Outfit for a day", price="1.99", name="Dress it for a day", desc="The whole world sees it for 24 hours."),
    dict(id="leaves.20", ref="20 leaves", price="1.99", name="20 leaves", desc="Leaves choose what the world votes on."),
    dict(id="candle.1", ref="Candle", price="0.99", name="A candle on a grave", desc="Burns on a grave for everyone to see."),
]


def pem(raw):
    """The key as pasted into the secret: with or without its BEGIN/END lines, with real or escaped line breaks."""
    body = raw.replace("\\n", "\n").replace("\r", "")
    body = "".join(l.strip() for l in body.split("\n") if l.strip() and "PRIVATE KEY" not in l).replace(" ", "")
    return "-----BEGIN PRIVATE KEY-----\n" + "\n".join(body[i:i + 64] for i in range(0, len(body), 64)) + "\n-----END PRIVATE KEY-----\n"

_token = [None, 0]
def headers():
    if time.time() > _token[1] - 60:
        exp = int(time.time()) + 900
        _token[0] = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": exp, "aud": "appstoreconnect-v1"},
                               pem(os.environ["ASC_KEY"]), algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})
        _token[1] = exp
    return {"Authorization": "Bearer " + _token[0]}

problems = []
def call(method, path, body=None, params=None, quiet=False):
    url = path if path.startswith("http") else API + path
    for attempt in range(4):
        r = requests.request(method, url, headers=headers(), json=body, params=params, timeout=60)
        if r.status_code in (429, 500, 502, 503, 504): time.sleep(3 * (attempt + 1)); continue
        break
    if r.status_code >= 300:
        if not quiet:
            msg = f"{method} {path.split('?')[0]} -> {r.status_code} {r.text[:500]}"
            print("PROBLEM:", msg); problems.append(msg)
        return None
    return r.json() if r.text else {}

def pages(path, params=None):
    out, url = [], path
    while url:
        d = call("GET", url, params=params); params = None
        if not d: break
        out += d["data"]; url = d.get("links", {}).get("next")
    return out

def rel(kind, ident): return {"data": {"type": kind, "id": ident}}

def main():
    apps = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})
    if not apps or not apps["data"]: sys.exit(f"No app with bundle id {BUNDLE} in App Store Connect")
    app = apps["data"][0]["id"]
    print("app", app, apps["data"][0]["attributes"].get("name"))
    territories = [t["id"] for t in pages("/v1/territories", {"limit": 200})]
    print(len(territories), "territories")
    iaps = {i["attributes"]["productId"]: i for i in pages(f"/v1/apps/{app}/inAppPurchasesV2", {"limit": 50})}
    for item in ITEMS:
        pid = BUNDLE + "." + item["id"]
        iap = iaps.get(pid)
        if not iap:
            d = call("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases", "attributes": {
                "name": item["ref"], "productId": pid, "inAppPurchaseType": "CONSUMABLE"},
                "relationships": {"app": rel("apps", app)}}})
            if not d: continue
            iap = d["data"]; print(pid, "created")
        iid = iap["id"]
        have = {l["attributes"]["locale"] for l in pages(f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations")}
        if "en-US" not in have:
            call("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
                 "attributes": {"name": item["name"], "description": item["desc"], "locale": "en-US"}, "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid)}}})
        if call("GET", f"/v2/inAppPurchases/{iid}/inAppPurchaseAvailability", quiet=True) is None:
            call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True},
                 "relationships": {"inAppPurchase": rel("inAppPurchases", iid),
                                   "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}})
        if call("GET", f"/v2/inAppPurchases/{iid}/iapPriceSchedule", quiet=True) is None or \
           not pages(f"/v1/inAppPurchasePriceSchedules/{iid}/manualPrices", {"limit": 5}):
            points = pages(f"/v2/inAppPurchases/{iid}/pricePoints", {"filter[territory]": BASE, "limit": 200})
            point = next((p for p in points if p["attributes"]["customerPrice"] in (item["price"], item["price"].rstrip("0"))), None)
            if not point: problems.append(f"{pid}: no {item['price']} price point"); print("PROBLEM: no price point for", pid); continue
            if call("POST", "/v1/inAppPurchasePriceSchedules", {"data": {"type": "inAppPurchasePriceSchedules",
                     "relationships": {"inAppPurchase": rel("inAppPurchases", iid), "baseTerritory": rel("territories", BASE),
                                       "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p1}"}]}}},
                     "included": [{"type": "inAppPurchasePrices", "id": "${p1}", "attributes": {"startDate": None},
                                   "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid),
                                                     "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", point["id"])}}]}):
                print(pid, "price", item["price"])
    for i in pages(f"/v1/apps/{app}/inAppPurchasesV2", {"limit": 50}): print("STATE", i["attributes"]["productId"], i["attributes"]["state"])
    print(len(problems), "problems")
    sys.exit(1 if problems else 0)

main()
