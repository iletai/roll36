#!/usr/bin/env bash
# Every screen from the real app with demo rolls, iPhone 6.9-inch (1320x2868). Runs on a macOS runner; output: appstore/raw/<locale>/*.png
set -euo pipefail
LOCALE="${LOCALE:-vi}"; case "$LOCALE" in vi) REGION=vi_VN ;; *) REGION=en_US ;; esac
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
BUNDLE=com.lequangtrongtai.roll36; OUT="$ROOT/appstore/raw/$LOCALE"
xcodegen generate
PHONE=$(xcrun simctl list devices available -j | python3 -c "
import json,re,sys
found=[x for r in json.load(sys.stdin)['devices'].values() for x in r if re.search('iPhone.*Pro Max',x['name'])]
print(sorted(found,key=lambda x:x['name'])[-1]['udid'])")
xcodebuild build -project ROLL36.xcodeproj -scheme ROLL36 -configuration Debug-Prod -destination "id=$PHONE" \
  -derivedDataPath "$ROOT/build" CODE_SIGNING_ALLOWED=NO SWIFT_OPTIMIZATION_LEVEL=-O 2>&1 | grep -E "error:|BUILD" | head -40
APP="$ROOT/build/Build/Products/Debug-Prod-iphonesimulator/ROLL36.app"
xcrun simctl boot "$PHONE" || true
xcrun simctl bootstatus "$PHONE" -b
xcrun simctl status_bar "$PHONE" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
xcrun simctl install "$PHONE" "$APP"
mkdir -p "$OUT"
GONE=""
start() { # start <light|dark> <app arguments...>
  local theme=$1; shift
  xcrun simctl terminate "$PHONE" "$BUNDLE" 2>/dev/null || true
  xcrun simctl launch "$PHONE" "$BUNDLE" -AppleLanguages "($LOCALE)" -AppleLocale "$REGION" -look.theme "$theme" -demoSeed "$@" >/dev/null
}
shot() { # shot <name> <light|dark> <wait> <app arguments...>
  local name=$1 theme=$2 wait=$3; shift 3
  start "$theme" "$@"
  sleep "$wait"
  xcrun simctl io "$PHONE" screenshot "$OUT/$name.png" >/dev/null 2>&1
  case "$(xcrun simctl spawn "$PHONE" launchctl list)" in *"$BUNDLE"*) ;; *) GONE="$GONE $name" ;; esac
}
S="-onboardingSeen YES"
# shellcheck disable=SC2086
start dark $S; sleep 75   # develops the demo rolls once
shot hello dark 4 -onboardingSeen NO
for t in light dark; do
  # shellcheck disable=SC2086
  shot "camera-$t" $t 5 $S
  for name in load darkroom sheet frame library detail paywall paywall-all settings guide update offer broken import-empty; do
    # shellcheck disable=SC2086
    shot "$name-$t" $t 4 $S -screen "$name"
  done
  # shellcheck disable=SC2086
  shot "import-$t" $t 7 $S -screen import -seedImport
done
# The same screens with the full set bought (no prices): what the store pictures use. Last, since the app remembers it.
for t in light dark; do
  for name in load darkroom library detail settings; do
    # shellcheck disable=SC2086
    shot "$name-owned-$t" $t 5 $S -ownsAll -screen "$name"
  done
  # shellcheck disable=SC2086
  shot "import-owned-$t" $t 7 $S -ownsAll -screen import -seedImport
done
ls "$OUT" | tr '\n' ' '
if [ -n "$GONE" ]; then
  echo "error: the app ended on$GONE"
  f=$(ls -t ~/Library/Logs/DiagnosticReports/ROLL36-*.ips 2>/dev/null | head -1) || true
  [ -z "$f" ] || python3 - "$f" <<'PY'
import json,sys
r=json.loads(open(sys.argv[1]).read().split("\n",1)[1]); print("error: crash",r.get("exception"),r.get("asi"))
t=next(t for t in r["threads"] if t.get("triggered")); im=r["usedImages"]
for f in t["frames"][:40]: print("error: frame",im[f["imageIndex"]].get("name"),f.get("symbol"),f.get("sourceFile",""),f.get("sourceLine",""))
PY
fi
