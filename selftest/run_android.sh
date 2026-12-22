#!/bin/bash
mkdir -p out
adb install -r MLAB.apk || exit 1
adb logcat -c
adb shell monkey -p cz.m.lab -c android.intent.category.LAUNCHER 1 >/dev/null
D=/sdcard/Android/data/cz.m.lab/files/selftest
for i in $(seq 1 200); do
  sleep 5
  adb shell cat $D/report.json 2>/dev/null | grep -q '"done":true' && break
  [ $i -gt 6 ] && ! adb shell pidof cz.m.lab >/dev/null && { echo "APLIKACE SPADLA"; break; }
done
adb exec-out screencap -p > out/screen.png
adb pull $D/. out/ >/dev/null
adb logcat -d > out/logcat.txt
grep -E "FATAL|AndroidRuntime|F DEBUG|SELFTEST|flutter " out/logcat.txt | tail -60
python3 selftest/report.py
