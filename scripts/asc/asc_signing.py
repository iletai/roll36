#!/usr/bin/env python3
"""Chứng chỉ phân phối tạm cho một lần upload, rồi thu hồi.

  python3 scripts/asc_signing.py create OUT_DIR   # tạo khoá, CSR, cert DISTRIBUTION, profile App Store cho app + widget
  python3 scripts/asc_signing.py revoke OUT_DIR   # thu hồi cert và xoá profile đã tạo

Khoá API qua ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_CONTENT_BASE64.
"""
import base64, json, os, subprocess, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from asc_api import call, BUNDLE_ID, CFG  # noqa: E402


def create(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    key, csr = out / "dist.key", out / "dist.csr"
    subprocess.run(["openssl", "genrsa", "-out", str(key), "2048"], check=True, capture_output=True)
    subprocess.run(["openssl", "req", "-new", "-key", str(key), "-out", str(csr),
                    "-subj", "/CN=CI/O=iletai/C=VN"], check=True, capture_output=True)
    cert = None
    for ctype in ("IOS_DISTRIBUTION", "DISTRIBUTION"):
        try:
            cert = call("POST", "/v1/certificates", {"data": {"type": "certificates", "attributes": {
                "certificateType": ctype, "csrContent": csr.read_text()}}})["data"]
            print("Loại chứng chỉ:", ctype)
            (out / "cert_name").write_text("iOS Distribution" if ctype == "IOS_DISTRIBUTION" else "Apple Distribution")
            break
        except SystemExit:
            continue
    if cert is None:
        sys.exit("Không tạo được chứng chỉ phân phối: tài khoản đã đủ số chứng chỉ")
    (out / "cert_id").write_text(cert["id"])
    (out / "dist.cer").write_bytes(base64.b64decode(cert["attributes"]["certificateContent"]))

    # One App Store profile per signed bundle: the app and its widget extension.
    # The archive step (automatic signing) registers the extension id and the App Group first.
    profiles = {}
    for identifier in (BUNDLE_ID,):
        found = call("GET", f"/v1/bundleIds?filter[identifier]={identifier}")["data"]
        bundle = next((b for b in found if b["attributes"]["identifier"] == identifier), None)
        if bundle is None:
            sys.exit(f"Bundle id {identifier} is not registered")
        name = f"{CFG['ascii_name']} AppStore CI {identifier.rsplit('.', 1)[-1]} {int(time.time())}"
        prof = call("POST", "/v1/profiles", {"data": {"type": "profiles",
            "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}},
                "certificates": {"data": [{"type": "certificates", "id": cert["id"]}]}}}})["data"]
        path = out / f"{identifier}.mobileprovision"
        path.write_bytes(base64.b64decode(prof["attributes"]["profileContent"]))
        profiles[identifier] = {"id": prof["id"], "name": name, "path": str(path)}
        print("Đã tạo profile", name)
    (out / "profiles.json").write_text(json.dumps(profiles, indent=2))
    print("Đã tạo chứng chỉ tạm và", len(profiles), "profile")


def revoke(out: Path) -> None:
    if (out / "profiles.json").exists():
        for item in json.loads((out / "profiles.json").read_text()).values():
            call("DELETE", f"/v1/profiles/{item['id']}")
        print("Đã xoá profile tạm")
    if (out / "cert_id").exists():
        call("DELETE", f"/v1/certificates/{(out / 'cert_id').read_text()}")
        print("Đã thu hồi chứng chỉ tạm")


if __name__ == "__main__":
    {"create": create, "revoke": revoke}[sys.argv[1]](Path(sys.argv[2]))
