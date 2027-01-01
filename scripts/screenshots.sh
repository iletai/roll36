#!/usr/bin/env bash
# Upgrade check: the version on sale makes rolls, 1.1 is installed over it, and every roll, frame and picture must still be there.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
B=com.lequangtrongtai.roll36; OUT="$ROOT/appstore/raw/$LOCALE"; mkdir -p "$OUT"
PHONE=$(xcrun simctl list devices available -j | python3 -c "
import json,re,sys
found=[x for r in json.load(sys.stdin)['devices'].values() for x in r if re.search('iPhone.*Pro Max',x['name'])]
print(sorted(found,key=lambda x:x['name'])[-1]['udid'])")
OLD="$RUNNER_TEMP/old"; git clone -q --depth 1 --branch 1.0.1 https://github.com/iletai/roll36.git "$OLD"
build() { (cd "$1" && xcodegen generate >/dev/null && xcodebuild build -project ROLL36.xcodeproj -scheme ROLL36 -configuration Debug-Prod -destination "id=$PHONE" -derivedDataPath "$1/build" CODE_SIGNING_ALLOWED=NO SWIFT_OPTIMIZATION_LEVEL=-O 2>&1 | grep -E "error:|BUILD" | head -20); }
build "$OLD"; build "$ROOT"
A=build/Build/Products/Debug-Prod-iphonesimulator/ROLL36.app
xcrun simctl boot "$PHONE" || true; xcrun simctl bootstatus "$PHONE" -b
xcrun simctl install "$PHONE" "$OLD/$A"
D=$(xcrun simctl get_app_container "$PHONE" $B data); mkdir -p "$D/Documents/DemoPhotos"; cp "$OLD"/docs/screenshot-assets/photo-*.jpg "$D/Documents/DemoPhotos/"
go() { xcrun simctl terminate "$PHONE" $B 2>/dev/null || true; xcrun simctl launch "$PHONE" $B -AppleLanguages "($LOCALE)" -AppleLocale vi_VN -onboardingSeen YES "$@" >/dev/null; }
pic() { xcrun simctl io "$PHONE" screenshot "$OUT/$1.png" >/dev/null 2>&1; }
state() { D=$(xcrun simctl get_app_container "$PHONE" $B data); python3 - "$D" <<'PY'
import glob,hashlib,os,sqlite3,sys
root=sys.argv[1]; db=[f for f in glob.glob(root+"/Library/Application Support/*.store")]; print("store",[os.path.basename(x) for x in db])
c=sqlite3.connect(db[0]); print("rolls",c.execute("select ZSTOCKID,ZCAPACITY,ZCREATEDAT,ZFINISHEDAT,ZDEVELOPSTARTEDAT from ZROLL order by ZCREATEDAT").fetchall())
print("shots",c.execute("select count(*),min(ZCAPTUREDAT),max(ZCAPTUREDAT),sum(ZINDEX) from ZSHOT").fetchall())
names=[x for r in c.execute("select ZIMAGEFILENAME,ZTHUMBNAILFILENAME from ZSHOT") for x in r]
files={os.path.basename(f):f for f in glob.glob(root+"/**/*.jpg",recursive=True)}
print("pictures named",len(names),"missing",sum(n not in files for n in names),"hash",hashlib.sha256("".join(hashlib.sha256(open(files[n],"rb").read()).hexdigest() for n in sorted(names) if n in files).encode()).hexdigest()[:16])
PY
}
go -demoSeed; sleep 75; xcrun simctl terminate "$PHONE" $B; sleep 2
echo "== before"; state | tee "$RUNNER_TEMP/a"
xcrun simctl install "$PHONE" "$ROOT/$A"
go -look.theme light; sleep 7; pic up-camera
go -look.theme light -screen darkroom; sleep 6; pic up-darkroom
go -look.theme dark -screen darkroom; sleep 6; pic up-darkroom-dark
xcrun simctl terminate "$PHONE" $B; sleep 2
echo "== after"; state | tee "$RUNNER_TEMP/b"
if cmp "$RUNNER_TEMP/a" "$RUNNER_TEMP/b"; then echo "upgrade: nothing lost"; else echo "error: upgrade changed something"; fi
