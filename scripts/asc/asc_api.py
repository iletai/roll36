#!/usr/bin/env python3
"""App Store Connect API with the team API key (env ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_CONTENT_BASE64).
App values come from appstore/app.json. ASC_BUNDLE_ID overrides the bundle id.

  python3 scripts/asc/asc_api.py check        # read-only: key works, bundle id, app record
  python3 scripts/asc/asc_api.py testflight   # internal TestFlight group with every build
  python3 scripts/asc/asc_api.py next-build   # next build number for this record
"""
import base64, json, os, sys, time, urllib.error, urllib.request
from pathlib import Path

import jwt  # PyJWT

API = "https://api.appstoreconnect.apple.com"
ROOT = Path(__file__).resolve().parents[2]
CFG = json.loads((ROOT / "appstore/app.json").read_text(encoding="utf-8"))
BUNDLE_ID = os.environ.get("ASC_BUNDLE_ID") or CFG["bundle_id"]


def token() -> str:
    key = base64.b64decode(os.environ["ASC_KEY_CONTENT_BASE64"]).decode()
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method: str, path: str, body: dict | None = None, quiet: bool = False) -> dict:
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        msg = e.read().decode()
        if not quiet:
            print(f"{method} {path} -> HTTP {e.code}\n{msg[:1500]}", file=sys.stderr)
        sys.exit(1)


def find_bundle() -> dict | None:
    data = call("GET", f"/v1/bundleIds?filter[identifier]={BUNDLE_ID}")["data"]
    return next((b for b in data if b["attributes"]["identifier"] == BUNDLE_ID), None)


def find_app() -> dict | None:
    data = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}")["data"]
    # The filter also answers with ids that only start the same (…roll36.dev): take the exact one.
    return next((a for a in data if a["attributes"]["bundleId"] == BUNDLE_ID), None)


def check() -> None:
    apps = call("GET", "/v1/apps?limit=200")["data"]
    print(f"API key OK, {len(apps)} apps on the account")
    print("Bundle id", BUNDLE_ID, "registered" if find_bundle() else "NOT registered")
    app = find_app()
    print("App record", f"exists (id {app['id']}, {app['attributes']['name']})" if app else "MISSING (create it on the App Store Connect website)")


def testflight() -> None:
    app = find_app() or sys.exit("No app record")
    groups = call("GET", f"/v1/apps/{app['id']}/betaGroups?limit=50")["data"]
    group = next((g for g in groups if g["attributes"].get("isInternalGroup")), None)
    if group:
        print("Internal group exists:", group["attributes"]["name"])
    else:
        group = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {
            "name": "Nội bộ", "isInternalGroup": True, "hasAccessToAllBuilds": True},
            "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})["data"]
        print("Created internal group Nội bộ (all builds)")
    try:
        users = call("GET", "/v1/users?limit=50", quiet=True).get("data", [])
    except SystemExit:
        users = []
    existing = {t["attributes"].get("email", "").lower()
                for t in call("GET", f"/v1/betaGroups/{group['id']}/betaTesters?limit=200")["data"]}
    for u in users:
        a = u["attributes"]
        email = (a.get("username") or "").lower()
        # Only the owner: nobody else on the account gets an invitation from here.
        if "ACCOUNT_HOLDER" not in (a.get("roles") or []) or not email or email in existing:
            continue
        try:
            call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {
                "email": email, "firstName": a.get("firstName") or "", "lastName": a.get("lastName") or ""},
                "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": group["id"]}]}}}}, quiet=True)
        except SystemExit:
            pass
    total = len(call("GET", f"/v1/betaGroups/{group['id']}/betaTesters?limit=200")["data"])
    print(f"Internal group has {total} testers")


def next_build() -> None:
    app = find_app()
    if not app:
        print(1)
        return
    builds = call("GET", f"/v1/builds?filter[app]={app['id']}&sort=-uploadedDate&limit=50&fields[builds]=version")["data"]
    nums = [int(b["attributes"]["version"]) for b in builds if b["attributes"]["version"].isdigit()]
    print(max(nums, default=0) + 1)


if __name__ == "__main__":
    {"check": check, "testflight": testflight, "next-build": next_build}[sys.argv[1]]()
