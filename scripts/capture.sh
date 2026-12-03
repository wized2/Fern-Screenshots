#!/usr/bin/env bash
set -eux
adb wait-for-device
sleep 3
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# Force system dark theme so Fern home renders in dark (Material You / system)
adb shell cmd uimode night yes || adb shell settings put secure ui_night_mode 2 || true
sleep 1

adb install -r -t -g apk/fern.apk

# Production release id vs debug build
if [ "${PKG_MODE:-release}" = "debug" ]; then
  PKG=com.endroid.fern.debug
else
  PKG=com.endroid.fern
fi
ACT=com.endroid.fern.MainActivity

for p in android.permission.POST_NOTIFICATIONS; do
  adb shell pm grant "$PKG" "$p" 2>/dev/null || true
done

adb shell am force-stop "$PKG" 2>/dev/null || true
adb shell am start -W -n "$PKG/$ACT" || adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1
sleep 6

dismiss_dialog() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
  python3 - <<'PY'
import re,subprocess
try:
  xml=open("/tmp/ui.xml",encoding="utf-8",errors="ignore").read()
except Exception:
  raise SystemExit(0)
for label in ("Allow","While using the app","ONLY THIS TIME","Only this time","OK","Got it","Continue"):
  m=re.search(r'(?:text|content-desc)="%s"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"'%re.escape(label), xml)
  if m:
    x1,y1,x2,y2=map(int,m.groups())
    subprocess.check_call(["adb","shell","input","tap",str((x1+x2)//2),str((y1+y2)//2)])
    print("dismissed", label)
    break
PY
  sleep 1
}
dismiss_dialog || true
dismiss_dialog || true

mkdir -p screenshots raw

tap() {
  local label="$1"
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1
  python3 - "$label" <<'PY'
import sys,re,subprocess
label=sys.argv[1]
xml=open("/tmp/ui.xml",encoding="utf-8",errors="ignore").read()
for attr in ("text","content-desc"):
    m=re.search(r'%s="%s"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"'%(attr,re.escape(label)), xml)
    if not m:
        m=re.search(r'%s="[^"]*%s[^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"'%(attr,re.escape(label)), xml)
    if m:
        x1,y1,x2,y2=map(int,m.groups())
        subprocess.check_call(["adb","shell","input","tap",str((x1+x2)//2),str((y1+y2)//2)])
        print("ok", label)
        sys.exit(0)
print("missing", label)
sys.exit(1)
PY
}

adb shell am start -n "$PKG/$ACT" >/dev/null 2>&1 || true
sleep 2
tap "Home" || true
sleep 2
# Primary: Fern home in dark theme
adb exec-out screencap -p > raw/01_home.png
cp raw/01_home.png raw/01_home_dark.png

# Also capture light home for store assets
adb shell cmd uimode night no || adb shell settings put secure ui_night_mode 1 || true
sleep 2
adb shell am force-stop "$PKG" 2>/dev/null || true
adb shell am start -W -n "$PKG/$ACT" >/dev/null 2>&1 || true
sleep 4
tap "Home" || true
sleep 2
adb exec-out screencap -p > raw/01_home_light.png

# Restore dark for the rest of the flow (Details / Apps / Settings)
adb shell cmd uimode night yes || adb shell settings put secure ui_night_mode 2 || true
sleep 2
adb shell am force-stop "$PKG" 2>/dev/null || true
adb shell am start -W -n "$PKG/$ACT" >/dev/null 2>&1 || true
sleep 4
tap "Home" || true
sleep 1

tap "Details" || true
sleep 3
adb exec-out screencap -p > raw/02_details.png

tap "Apps" || true
sleep 3
adb exec-out screencap -p > raw/03_apps.png

tap "More" || true
sleep 3
adb exec-out screencap -p > raw/05_more.png

tap "Settings" || true
sleep 3
adb exec-out screencap -p > raw/04_settings.png

python3 <<'PY'
from pathlib import Path
from PIL import Image, ImageDraw
RAW, OUT = Path("raw"), Path("screenshots")
OUT.mkdir(exist_ok=True)
BEZEL, RADIUS, INNER, HOLE = 28, 90, 10, 18

def frame(src, dst):
    shot = Image.open(src).convert("RGBA")
    sw, sh = shot.size
    bw, bh = sw + 2*(BEZEL+INNER), sh + 2*(BEZEL+INNER)
    body = Image.new("RGBA", (bw, bh), (0,0,0,0))
    d = ImageDraw.Draw(body)
    d.rounded_rectangle((0,0,bw-1,bh-1), radius=RADIUS, fill=(18,18,20,255))
    d.rounded_rectangle((1,1,bw-2,bh-2), radius=RADIUS-1, outline=(55,55,60,255), width=2)
    d.rounded_rectangle((BEZEL,BEZEL,bw-BEZEL-1,bh-BEZEL-1), radius=RADIUS-BEZEL//2, fill=(0,0,0,255))
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0,0,sw-1,sh-1), radius=max(24,RADIUS-BEZEL), fill=255)
    body.paste(shot, (BEZEL+INNER, BEZEL+INNER), mask)
    cx, cy = bw//2, BEZEL+INNER+28
    d.ellipse((cx-HOLE,cy-HOLE,cx+HOLE,cy+HOLE), fill=(8,8,10,255))
    d.ellipse((cx-HOLE+4,cy-HOLE+4,cx+HOLE-4,cy+HOLE-4), fill=(25,28,40,255))
    d.rounded_rectangle((bw-6,int(bh*0.28),bw-1,int(bh*0.28)+90), radius=3, fill=(40,40,44,255))
    d.rounded_rectangle((0,int(bh*0.24),5,int(bh*0.24)+60), radius=3, fill=(40,40,44,255))
    d.rounded_rectangle((0,int(bh*0.24)+75,5,int(bh*0.24)+150), radius=3, fill=(40,40,44,255))
    body.save(dst)

names = ["01_home.png","02_details.png","03_apps.png","04_settings.png","05_more.png"]
extras = ["01_home_dark.png","01_home_light.png"]
for n in names + extras:
    p = RAW/n
    if n in extras and not p.exists():
        print("skip missing extra", n)
        continue
    assert p.exists(), n
    assert p.stat().st_size > 20000, (n, p.stat().st_size)
    frame(p, OUT/n)
    (OUT/f"raw_{n}").write_bytes(p.read_bytes())
    print("ok", n, p.stat().st_size)
print("all screenshots ok")
PY
ls -la screenshots
