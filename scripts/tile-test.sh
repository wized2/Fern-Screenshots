#!/usr/bin/env bash
# Reproduces the quick settings tile on an Android 12 emulator.
PKG=com.endroid.fern.debug
TILE=$PKG/com.endroid.fern.overlay.OverlayTileService
adb root; sleep 3
state() {
  echo "--- $1"
  adb shell dumpsys activity services $PKG | grep -E "ServiceRecord|isForeground" || echo "(no Fern services)"
  adb shell cat /data/data/$PKG/shared_prefs/fern.xml 2>/dev/null | grep overlay_enabled || echo "(overlay_enabled unset)"
  adb shell dumpsys window windows | grep -c "Window #.*$PKG" 
}
click() {
  adb logcat -c
  adb shell cmd statusbar expand-settings; sleep 3
  adb shell cmd statusbar click-tile $TILE; sleep 5
  adb shell cmd statusbar collapse; sleep 2
  state "$1"
  adb shell dumpsys activity activities | grep -m1 mResumedActivity
  adb logcat -d | grep -E "Toast|FATAL" | grep -i fern | tail -5
  adb logcat -d | grep -iE "$PKG|OverlayTile|ForegroundService|AndroidRuntime|TileLifecycle|TileService|Background activity" | tail -40
}
for apk in apk/*.apk; do
  echo "=================== $apk"
  adb uninstall $PKG >/dev/null 2>&1
  adb install -r "$apk"
  adb shell am start -W -n $PKG/.MainActivity; sleep 4
  adb shell input keyevent HOME
  adb shell cmd statusbar add-tile $TILE; sleep 3
  adb shell settings get secure sysui_qs_tiles
  click "tap without overlay permission"
  adb shell input keyevent HOME; sleep 1
  adb shell appops set $PKG SYSTEM_ALERT_WINDOW allow
  click "first tap with permission"
  click "second tap"
  adb shell am kill $PKG; sleep 2
  click "tap after process killed"
  adb shell am force-stop $PKG; sleep 2
  click "tap after force stop"
done
