#!/bin/bash
# Spusti test v emulatoru a stahne vysledky. Kazdy prikaz ma limit, stary Android obcas neodpovi.
mkdir -p out
A() { timeout 60 adb "$@"; }
A root; sleep 3; A wait-for-device # Android 11 jinak slozku aplikace neukaze
timeout 300 adb install -r -g MLAB.apk || { echo "instalace se nepovedla, zkousim znovu"; adb kill-server; sleep 10; timeout 300 adb install -r -g MLAB.apk; } || exit 1
A logcat -c
A shell monkey -p cz.m.lab -c android.intent.category.LAUNCHER 1 >/dev/null
D=/sdcard/Android/data/cz.m.lab/files/selftest
for i in $(seq 1 180); do
  sleep 5
  A logcat -d -s flutter > out/run.txt 2>/dev/null
  grep -q "SELFTEST DONE" out/run.txt && break
  [ $((i % 12)) = 0 ] && { echo "[$((i * 5)) s] $(grep SELFTEST out/run.txt | tail -1 | cut -c1-160)"; }
  # cerstvy emulator obcas spusteni prehlizi: zkusit znovu
  [ $i -le 60 ] && [ $((i % 4)) = 0 ] && ! grep -q SELFTEST out/run.txt && [ -z "$(A shell 'ps -A 2>/dev/null || ps' | grep cz.m.lab)" ] && { echo "znovu spoustim"; A shell am start -n cz.m.lab/.MainActivity || A shell monkey -p cz.m.lab -c android.intent.category.LAUNCHER 1 >/dev/null; continue; }
  [ $i -gt 8 ] && [ -z "$(A shell 'ps -A 2>/dev/null || ps' | grep cz.m.lab)" ] && { echo "APLIKACE SPADLA"; break; }
done
timeout 60 adb exec-out screencap -p > out/screen.png
timeout 120 adb pull $D/. out/ >/dev/null || timeout 120 adb pull /data/media/0/Android/data/cz.m.lab/files/selftest/. out/ >/dev/null
timeout 120 adb logcat -d > out/logcat.txt
echo "--- zaznam"
grep -E "MediaCodec|OMX|CCodec|MLAB|VideoFrames" out/logcat.txt | grep " [EW] " | cut -c1-220 | tail -15
grep -E "FATAL|AndroidRuntime|F DEBUG|flutter |W MLAB|E MLAB" out/logcat.txt | cut -c1-300 | tail -90
grep -q "Dekodér neodpovídá" out/logcat.txt && { python3 selftest/report.py; echo "CHYBA dekoder se zasekl"; exit 1; }
python3 selftest/report.py
