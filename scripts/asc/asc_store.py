#!/usr/bin/env python3
"""App Store Connect for ROLL 36. Read-only for now: `status` prints what is on sale, prices, reviews and diagnostics."""
import json, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from asc_api import call, find_app  # noqa: E402


def soft(path: str) -> dict:
    try:
        return call("GET", path, quiet=True)
    except SystemExit:
        return {"data": [], "refused": path}


def status() -> None:
    app = find_app() or sys.exit("No app record")
    aid = app["id"]
    print("APP", aid, json.dumps(app["attributes"], ensure_ascii=False))
    for v in call("GET", f"/v1/apps/{aid}/appStoreVersions?limit=10&include=build")["data"]:
        a = v["attributes"]
        print("VERSION", a["versionString"], a["appStoreState"], a.get("releaseType"), a.get("createdDate"), (v["relationships"].get("build", {}).get("data") or {}).get("id"))
        for loc in soft(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")["data"]:
            l = loc["attributes"]
            sets = soft(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets?include=appScreenshots")
            shots = [x["attributes"]["fileName"] for x in sets.get("included", []) if x["type"] == "appScreenshots"]
            print("  LOC", l["locale"], "keywords:", l.get("keywords"), "| new:", l.get("whatsNew"), "| shots:", shots)
    for b in call("GET", f"/v1/builds?filter[app]={aid}&sort=-uploadedDate&limit=10&include=preReleaseVersion")["data"]:
        print("BUILD", b["id"], b["attributes"]["version"], b["attributes"]["uploadedDate"], b["attributes"]["processingState"], "min", b["attributes"].get("minOsVersion"))
        for d in soft(f"/v1/builds/{b['id']}/diagnosticSignatures?limit=50")["data"]:
            print("   DIAG", json.dumps(d["attributes"], ensure_ascii=False)[:600])
        pm = soft(f"/v1/builds/{b['id']}/perfPowerMetrics")
        print("   PERF", json.dumps(pm)[:400])
    for p in call("GET", f"/v1/apps/{aid}/inAppPurchasesV2?limit=50")["data"]:
        out = {}
        for t in ("USA", "VNM"):
            s = soft(f"/v1/inAppPurchasePriceSchedules/{p['id']}/manualPrices?filter[territory]={t}&include=inAppPurchasePricePoint")
            if not s["data"]:
                s = soft(f"/v1/inAppPurchasePriceSchedules/{p['id']}/automaticPrices?filter[territory]={t}&include=inAppPurchasePricePoint")
            out[t] = [(i["attributes"]["customerPrice"]) for i in s.get("included", [])] + [x["attributes"].get("startDate") for x in s["data"]]
        print("IAP", p["attributes"]["productId"], p["attributes"]["state"], p["attributes"]["inAppPurchaseType"], json.dumps(out))
    for r in soft(f"/v1/apps/{aid}/customerReviews?limit=100&sort=-createdDate")["data"]:
        a = r["attributes"]
        print("REVIEW", a["rating"], a["territory"], a["createdDate"], a["title"], "|", a["body"])
    print("SUBMISSIONS", [(x["attributes"]["state"], x["attributes"].get("submittedDate")) for x in soft(f"/v1/reviewSubmissions?filter[app]={aid}&limit=10")["data"]])


if __name__ == "__main__":
    {"status": status}[sys.argv[1]]()
