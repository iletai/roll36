#!/usr/bin/env bash
# Archive the Prod app and upload it to App Store Connect (TestFlight) with the API key alone:
# automatic signing registers ids, then a temporary distribution certificate signs the export and is revoked.
# Needs macOS with Xcode, xcodegen, python3 (pyjwt, cryptography) and env ASC_KEY_ID, ASC_ISSUER_ID,
# ASC_KEY_CONTENT_BASE64. Used by .github/workflows/release.yml and by iletai/ios-build-runner (task release).
# Usage: scripts/asc/release.sh [work_dir]   (prints the uploaded build number last)
set -euo pipefail
cd "$(dirname "$0")/../.."

WORK=${1:-${RUNNER_TEMP:-$(mktemp -d)}}
mkdir -p "$WORK"
for v in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_CONTENT_BASE64; do
  [ -n "${!v:-}" ] || { echo "Missing env $v" >&2; exit 1; }
done
TEAM=${APPLE_TEAM_ID:-$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' Config/Shared.xcconfig | head -1 | tr -d ' ')}
[ -n "$TEAM" ] || { echo "No DEVELOPMENT_TEAM in Config/Shared.xcconfig" >&2; exit 1; }
PROJECT=$(sed -n 's/^name: *//p' project.yml | head -1 | tr -d ' "')
SCHEME=${RELEASE_SCHEME:-$PROJECT}
CONFIG=${RELEASE_CONFIGURATION:-Release-Prod}

KEY="$WORK/AuthKey.p8"
printf '%s' "$ASC_KEY_CONTENT_BASE64" | base64 --decode > "$KEY"
chmod 600 "$KEY"
AUTH=(-authenticationKeyPath "$KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")

cleanup() {
  python3 scripts/asc/asc_signing.py revoke "$WORK/sign" >/dev/null 2>&1 || true
  [ -n "${KC:-}" ] && security delete-keychain "$KC" >/dev/null 2>&1 || true
  rm -f "$KEY" "$WORK"/sign/*.p12 "$WORK"/sign/*.key
}
trap cleanup EXIT

BUILD_NUMBER=$(python3 scripts/asc/asc_api.py next-build)
echo "Build number $BUILD_NUMBER, scheme $SCHEME, $CONFIG"

command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate

# Manual signing from the start: a temporary App Store distribution certificate and profiles made with the
# API key. Automatic signing would create an Apple Development certificate on every fresh runner and stops
# once the account has reached its certificate limit.
python3 scripts/asc/asc_signing.py create "$WORK/sign"
KC="$WORK/ci.keychain-db"
KCPASS=$(openssl rand -hex 16)
security create-keychain -p "$KCPASS" "$KC"
security set-keychain-settings -lut 3600 "$KC"
security unlock-keychain -p "$KCPASS" "$KC"
openssl x509 -inform DER -in "$WORK/sign/dist.cer" -out "$WORK/sign/dist.pem"
P12PASS=$(openssl rand -hex 16)
openssl pkcs12 -export -legacy -inkey "$WORK/sign/dist.key" -in "$WORK/sign/dist.pem" -out "$WORK/sign/dist.p12" -passout "pass:$P12PASS" 2>/dev/null \
  || openssl pkcs12 -export -inkey "$WORK/sign/dist.key" -in "$WORK/sign/dist.pem" -out "$WORK/sign/dist.p12" -passout "pass:$P12PASS"
security import "$WORK/sign/dist.p12" -k "$KC" -P "$P12PASS" -T /usr/bin/codesign -T /usr/bin/security
security set-key-partition-list -S apple-tool:,apple: -s -k "$KCPASS" "$KC" >/dev/null
# shellcheck disable=SC2046
security list-keychains -d user -s "$KC" $(security list-keychains -d user | tr -d '"')
mkdir -p "$HOME/Library/MobileDevice/Provisioning Profiles"
for f in "$WORK"/sign/*.mobileprovision; do
  uuid=$(security cms -D -i "$f" | plutil -extract UUID raw -o - -)
  cp "$f" "$HOME/Library/MobileDevice/Provisioning Profiles/$uuid.mobileprovision"
done
# Sign by the certificate's SHA-1: Apple names it "iPhone Distribution: …" or "Apple Distribution: …" by type.
CERT_NAME=$(openssl x509 -in "$WORK/sign/dist.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
profile_name() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]]["name"])' "$WORK/sign/profiles.json" "$1"; }
BUNDLE_ID=$(sed -n 's/^APP_BUNDLE_IDENTIFIER *= *//p' Config/Prod.xcconfig | head -1 | tr -d ' ')
APP_PROFILE=$(profile_name "$BUNDLE_ID")
WIDGET_PROFILE=$(profile_name "$BUNDLE_ID.widgets")
echo "Signing with $CERT_NAME, profiles: $APP_PROFILE / $WIDGET_PROFILE"

xcodebuild archive -project "$PROJECT.xcodeproj" -scheme "$SCHEME" -configuration "$CONFIG" \
  -destination 'generic/platform=iOS' -archivePath "$WORK/App.xcarchive" \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$CERT_NAME" \
  APP_PROFILE_SPECIFIER="$APP_PROFILE" WIDGET_PROFILE_SPECIFIER="$WIDGET_PROFILE" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER"

python3 - "$TEAM" "$WORK/sign/profiles.json" "$WORK/export.plist" "$CERT_NAME" <<'PY'
import json, plistlib, sys
team, profiles, out, cert = sys.argv[1:5]
mapping = {bundle: item["name"] for bundle, item in json.load(open(profiles)).items()}
plistlib.dump({"method": "app-store-connect", "destination": "upload", "teamID": team,
               "signingStyle": "manual", "signingCertificate": cert,
               "provisioningProfiles": mapping, "uploadSymbols": True}, open(out, "wb"))
PY
xcodebuild -exportArchive -archivePath "$WORK/App.xcarchive" -exportOptionsPlist "$WORK/export.plist" \
  -exportPath "$WORK/export" "${AUTH[@]}"
echo "Uploaded build $BUILD_NUMBER"
