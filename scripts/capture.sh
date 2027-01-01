#!/usr/bin/env bash
set -euxo pipefail
adb wait-for-device
sleep 3
for s in window_animation_scale transition_animation_scale animator_duration_scale; do
  adb shell settings put global "$s" 0
done

# Clean status bar
adb shell settings put global sysui_demo_allowed 1
demo() { adb shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
demo enter
demo clock -e hhmm 0900
demo battery -e level 100 -e plugged false
demo notifications -e visible false

adb install -r -g apk/frond.apk
PKG=com.endroid.frond
mkdir -p screenshots raw

# Taps the element with this exact text or description. Fails if it never shows up.
tap() {
  for _ in 1 2 3 4 5; do
    adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
    adb pull /sdcard/ui.xml /tmp/ui.xml >/dev/null 2>&1 || true
    if python3 - "$1" <<'PY'
import sys, subprocess
import xml.etree.ElementTree as ET
label = sys.argv[1].lower()
for node in ET.parse("/tmp/ui.xml").iter("node"):
    if label in (node.get("text", "").lower(), node.get("content-desc", "").lower()):
        x1, y1, x2, y2 = map(int, node.get("bounds").replace("][", ",").strip("[]").split(","))
        subprocess.check_call(["adb", "shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2)])
        sys.exit(0)
sys.exit(1)
PY
    then sleep 3; return 0; fi
    sleep 2
  done
  echo "missing: $1"
  adb shell uiautomator dump /sdcard/ui.xml || true
  adb shell cat /sdcard/ui.xml | grep -oE '(text|content-desc|package)="[^"]+"' | sort | uniq -c || true
  adb exec-out screencap -p > "screenshots/failed.png"
  return 1
}
shot() { adb exec-out screencap -p > "raw/$1.png"; }
night() { adb shell cmd uimode night "$1"; sleep 2; }
launch() {
  adb shell am force-stop "$PKG"
  adb shell am start -W -n "$PKG/$PKG.MainActivity"
  sleep 4
}

night yes; launch; shot 01_home_dark
night no; launch; shot 01_home_light

night yes; launch
tap "New widget"; shot 02_create

launch
tap "Aurora clock"; shot 03_preview

# Put template widgets on the launcher. The second button is the launcher's own dialog.
for name in "Aurora clock" "Battery orb" "Calendar card"; do
  launch
  tap "$name"
  tap "Add to home screen"
  tap "Add to home screen"
done
adb shell input keyevent KEYCODE_HOME
sleep 5
shot 04_homescreen

launch; shot 05_saved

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

names = sorted(p.name for p in RAW.glob("*.png"))
assert len(names) == 6, names
for n in names:
    assert (RAW/n).stat().st_size > 20000, n
    frame(RAW/n, OUT/n)
    (OUT/f"raw_{n}").write_bytes((RAW/n).read_bytes())
    print("ok", n)
PY
