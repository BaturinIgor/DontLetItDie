#!/usr/bin/env python3
"""Puts the store texts (store/<locale>.md) into App Store Connect: name, subtitle, keywords, promotional text, description.

Changes only the version that is still being prepared and submits nothing. A text file serves the locales listed in SERVES.
Needs ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY in the environment. With --dry it only checks the lengths.
"""
import glob, hashlib, os, re, sys, time

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
BUNDLE = "com.baturin.dontletitdie"
API = "https://api.appstoreconnect.apple.com"
SITE = "https://dontletitdie.kevin-world.workers.dev"
SERVES = {"en-US": ["en-US", "en-GB", "en-AU", "en-CA"], "es-ES": ["es-ES", "es-MX"], "fr-FR": ["fr-FR", "fr-CA"]}
LIMITS = {"Name": 30, "Subtitle": 30, "Keywords": 100, "Promotional text": 170, "Description": 4000, "What's new": 4000}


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


def screenshots(vid, folder):
    """Puts the pictures of folder/<locale>/NN.png up as the 6.9-inch set of that locale, replacing what is there."""
    import requests
    locs = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations", params={"limit": 50})["data"]}
    for loc in sorted(os.listdir(folder)):
        files = sorted(glob.glob(os.path.join(folder, loc, "[0-9][0-9].png")))[:10]
        if loc not in locs or not files: continue
        sets = call("GET", f"/v1/appStoreVersionLocalizations/{locs[loc]}/appScreenshotSets", params={"limit": 50})["data"]
        one = next((x for x in sets if x["attributes"]["screenshotDisplayType"] == "APP_IPHONE_67"), None)
        if one:
            for old in call("GET", f"/v1/appScreenshotSets/{one['id']}/appScreenshots", params={"limit": 50})["data"]:
                call("DELETE", f"/v1/appScreenshots/{old['id']}")
            sid = one["id"]
        else:
            d = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": "APP_IPHONE_67"},
                     "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": locs[loc]}}}}})
            if not d: continue
            sid = d["data"]["id"]
        for path in files:
            blob = open(path, "rb").read()
            d = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(path), "fileSize": len(blob)},
                     "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": sid}}}}})
            if not d: continue
            bad = False
            for op in d["data"]["attributes"]["uploadOperations"]:
                r = requests.request(op["method"], op["url"], headers={h["name"]: h["value"] for h in op["requestHeaders"]},
                                     data=blob[op["offset"]:op["offset"] + op["length"]], timeout=180)
                if r.status_code >= 300: bad = True; problems.append(f"{loc} {path}: upload {r.status_code}"); print("PROBLEM: upload", loc, path, r.status_code)
            if bad: continue
            ok = call("PATCH", f"/v1/appScreenshots/{d['data']['id']}", {"data": {"type": "appScreenshots", "id": d["data"]["id"],
                      "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(blob).hexdigest()}}})
            print("screenshot", loc, os.path.basename(path), "ok" if ok is not None else "FAILED")

def prepare(app, info, vid):
    """Everything a first review needs besides texts and pictures. It sends nothing to review."""
    # Age rating: a cartoon creature dies of a flat battery and lies in a graveyard; players' names are shown after a person approved them.
    answers = dict(alcoholTobaccoOrDrugUseOrReferences="NONE", contests="NONE", gamblingSimulated="NONE", gunsOrOtherWeapons="NONE",
                   horrorOrFearThemes="INFREQUENT_OR_MILD", matureOrSuggestiveThemes="INFREQUENT_OR_MILD", medicalOrTreatmentInformation="NONE",
                   profanityOrCrudeHumor="NONE", sexualContentGraphicAndNudity="NONE", sexualContentOrNudity="NONE", violenceCartoonOrFantasy="NONE",
                   violenceRealistic="NONE", violenceRealisticProlongedGraphicOrSadistic="NONE", gambling=False, unrestrictedWebAccess=False,
                   lootBox=False, messagingAndChat=False, userGeneratedContent=True, advertising=False, parentalControls=False,
                   ageAssurance=False, healthOrWellnessTopics=False)
    import requests
    for _ in range(20):  # the list of questions changes; drop what this API version does not know and try again
        r = requests.patch(API + f"/v1/ageRatingDeclarations/{info}", headers=headers(), timeout=60,
                           json={"data": {"type": "ageRatingDeclarations", "id": info, "attributes": answers}})
        if r.status_code < 300: print("age rating ok", sorted(answers)); break
        missing = re.findall(r"value for the attribute '(\w+)'", r.text)
        if missing:  # a question this script did not know yet: the answer is no
            for k in missing: answers[k] = "NONE" if k in answers else False
            print("age rating: adding", missing); continue
        unknown = [k for k in answers if re.search(r"\b%s\b" % k, r.text)]
        if r.status_code not in (400, 409, 422) or not unknown: problems.append("age rating: " + r.text[:400]); print("PROBLEM: age rating", r.status_code, r.text[:400]); break
        print("age rating: dropping", unknown)
        for k in unknown: del answers[k]
    call("PATCH", f"/v1/apps/{app}", {"data": {"type": "apps", "id": app, "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}})
    # Free, everywhere.
    r = requests.get(API + f"/v1/apps/{app}/appPriceSchedule", headers=headers(), timeout=60)
    priced = r.status_code < 300 and requests.get(API + f"/v1/appPriceSchedules/{app}/manualPrices", headers=headers(), timeout=60).json().get("data")
    if not priced:
        points = call("GET", f"/v1/apps/{app}/appPricePoints", params={"filter[territory]": "USA", "limit": 200})
        free = next((q["id"] for q in (points or {}).get("data", []) if float(q["attributes"]["customerPrice"]) == 0), None)
        if free and call("POST", "/v1/appPriceSchedules", {"data": {"type": "appPriceSchedules", "relationships": {
                "app": {"data": {"type": "apps", "id": app}}, "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": "${p}"}]}}},
                "included": [{"type": "appPrices", "id": "${p}", "attributes": {"startDate": None},
                              "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": free}}}}]}) is not None: print("price: free")
    else: print("price already set")
    r = requests.get(API + f"/v1/apps/{app}/appAvailabilityV2", headers=headers(), timeout=60)
    if r.status_code >= 300:
        lands = [t["id"] for t in call("GET", "/v1/territories", params={"limit": 200})["data"]]
        if call("POST", "/v2/appAvailabilities", {"data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                "relationships": {"app": {"data": {"type": "apps", "id": app}},
                                  "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": "${%s}" % t} for t in lands]}}},
                "included": [{"type": "territoryAvailabilities", "id": "${%s}" % t, "attributes": {"available": True},
                              "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in lands]}) is not None: print("sold in", len(lands), "territories")
    else: print("territories already set")
    # Notes for the reviewer. The contact (name, phone) is the owner's to enter; it is never printed here.
    notes = re.sub(r"\*\*|^# .*\n", "", open(os.path.join(ROOT, "store", "review-notes.md"), encoding="utf-8").read(), flags=re.M).strip()[:4000]
    r = requests.get(API + f"/v1/appStoreVersions/{vid}/appStoreReviewDetail", headers=headers(), timeout=60)
    detail = r.json().get("data") if r.status_code < 300 else None
    attrs = {"notes": notes, "demoAccountRequired": False}
    if detail: ok = call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}})
    else: ok = call("POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
                    "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
    have = (detail or {}).get("attributes", {})
    print("review notes", "ok" if ok is not None else "FAILED", "| contact entered:", all(have.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")))
    call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "attributes": {"copyright": "2026 Dawnwell", "releaseType": "AFTER_APPROVAL"}}})
    builds = call("GET", "/v1/builds", params={"filter[app]": app, "sort": "-uploadedDate", "limit": 5, "filter[processingState]": "VALID"})
    if builds and builds["data"]:
        b = builds["data"][0]
        if call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": b["id"]}}) is not None: print("build", b["attributes"]["version"], "attached")
    else: print("no processed build yet")

def submit(app, vid):
    """Sends the version to App Review. Only on the owner's word (workflow input prepare=submit)."""
    subs = call("GET", f"/v1/apps/{app}/reviewSubmissions", params={"filter[platform]": "IOS", "filter[state]": "READY_FOR_REVIEW,UNRESOLVED_ISSUES", "limit": 5})
    sub = subs["data"][0]["id"] if subs and subs["data"] else None
    if not sub:
        d = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                 "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
        if not d: return
        sub = d["data"]["id"]
    # The draft may already hold purchases the owner added on the site: the version has to be in it too.
    items = call("GET", f"/v1/reviewSubmissions/{sub}/items", params={"limit": 50, "include": "appStoreVersion"})
    if items is None: return
    inside = any(((i.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}).get("id")) == vid for i in items["data"])
    print("draft items", len(items["data"]), "| version inside:", inside)
    if not inside:
        if call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}) is None: return
    want = os.environ.get("BUILD", "").strip()
    b = call("GET", f"/v1/appStoreVersions/{vid}/build")
    have = b["data"]["attributes"]["version"] if b and b.get("data") else None
    if not want or have != want: problems.append(f"build attached is {have}, expected {want or 'a number in the input build'}: not sent"); print("PROBLEM:", problems[-1]); return
    if call("PATCH", f"/v1/reviewSubmissions/{sub}", {"data": {"type": "reviewSubmissions", "id": sub, "attributes": {"submitted": True}}}) is not None:
        print("SUBMITTED for review")
    v = call("GET", f"/v1/appStoreVersions/{vid}")
    if v: print("version state", v["data"]["attributes"]["appStoreState"])


def main():
    pages = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "store", "*.md"))):
        name = os.path.basename(path)[:-3]
        if not re.fullmatch(r"[a-z]{2}(-[A-Z]{2})?", name): continue
        for loc in SERVES.get(name, [name]): pages[loc] = texts(path)
    print("locales", list(pages))
    if "--dry" in sys.argv: return
    app = call("GET", "/v1/apps", params={"filter[bundleId]": BUNDLE})["data"][0]["id"]
    if os.environ.get("PREPARE") in ("state", "release"):  # texts are locked once a version is approved: touch nothing else
        versions = call("GET", f"/v1/apps/{app}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 5})["data"]
        v = versions[0]; vid = v["id"]; print("version", v["attributes"]["versionString"], v["attributes"]["appStoreState"])
        if os.environ["PREPARE"] == "release":
            if v["attributes"]["appStoreState"] != "PENDING_DEVELOPER_RELEASE": problems.append("not waiting for release"); print("PROBLEM: not waiting for release")
            elif call("POST", "/v1/appStoreVersionReleaseRequests", {"data": {"type": "appStoreVersionReleaseRequests",
                      "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}) is not None:
                print("RELEASED"); v = call("GET", f"/v1/appStoreVersions/{vid}"); print("version state", v["data"]["attributes"]["appStoreState"])
        for i in call("GET", f"/v1/apps/{app}/inAppPurchasesV2", params={"limit": 50})["data"]: print("STATE", i["attributes"]["productId"], i["attributes"]["state"])
        b = call("GET", f"/v1/appStoreVersions/{vid}/build"); print("build", b["data"]["attributes"]["version"] if b and b.get("data") else None)
        print(len(problems), "problems"); sys.exit(1 if problems else 0)
    versions = call("GET", f"/v1/apps/{app}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 5})["data"]
    version = next((v for v in versions if v["attributes"]["appStoreState"] not in ("READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION")), None)
    if not version:  # everything is on sale: open the next version, the one the project is set to
        number = re.search(r'MARKETING_VERSION: *"?([0-9.]+)', open(os.path.join(ROOT, "ios", "project.yml")).read())[1]
        version = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": number, "releaseType": "AFTER_APPROVAL"},
                       "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})
        if not version: sys.exit(1)
        version = version["data"]
    infos = call("GET", f"/v1/apps/{app}/appInfos")["data"]
    info = next((i for i in infos if i["attributes"].get("appStoreState") != "READY_FOR_SALE"), infos[0])["id"]
    call("PATCH", f"/v1/appInfos/{info}", {"data": {"type": "appInfos", "id": info, "relationships": {
        "primaryCategory": {"data": {"type": "appCategories", "id": "ENTERTAINMENT"}}}}})
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appInfos/{info}/appInfoLocalizations", params={"limit": 50})["data"]}
    for loc, t in pages.items():
        put("appInfoLocalizations", "appInfos", "appInfo", info, have, loc,
            {"name": t["Name"], "subtitle": t["Subtitle"], "privacyPolicyUrl": SITE + "/privacy"})
    vid = version["id"]; print("version", version["attributes"]["versionString"], version["attributes"]["appStoreState"])
    have = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations", params={"limit": 50})["data"]}
    for loc, t in pages.items():
        put("appStoreVersionLocalizations", "appStoreVersions", "appStoreVersion", vid, have, loc,
            {"description": t["Description"], "keywords": t["Keywords"], "promotionalText": t["Promotional text"], "whatsNew": t["What's new"],
             "supportUrl": SITE + "/support", "marketingUrl": SITE})
    if os.environ.get("PREPARE") in ("only", "yes"): prepare(app, info, vid)
    if os.environ.get("PREPARE") == "state":
        for i in call("GET", f"/v1/apps/{app}/inAppPurchasesV2", params={"limit": 50})["data"]: print("STATE", i["attributes"]["productId"], i["attributes"]["state"])
        b = call("GET", f"/v1/appStoreVersions/{vid}/build"); print("build", b["data"]["attributes"]["version"] if b and b.get("data") else None)
        print(len(problems), "problems"); sys.exit(0)
    if os.environ.get("PREPARE") == "submit":
        prepare(app, info, vid); submit(app, vid); print(len(problems), "problems"); sys.exit(1 if problems else 0)
    if os.environ.get("SCREENS") and os.environ.get("PREPARE") not in ("only",) and os.path.isdir(os.environ["SCREENS"]): screenshots(vid, os.environ["SCREENS"])
    print(len(problems), "problems"); sys.exit(1 if problems else 0)


main()
