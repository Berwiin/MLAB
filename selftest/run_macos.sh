#!/bin/bash
mkdir -p out
rm -rf /tmp/mlabtest; mkdir /tmp/mlabtest
hdiutil attach MLAB-macOS.dmg -nobrowse -mountpoint /tmp/mlabdmg | tail -1
ls -la /tmp/mlabdmg; readlink /tmp/mlabdmg/Applications
open /tmp/mlabdmg; sleep 6; screencapture -x out/dmg.png
ditto /tmp/mlabdmg/MLAB.app /tmp/mlabtest/MLAB.app
APP=/tmp/mlabtest/MLAB.app
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | tail -3
open "$APP" --stdout /tmp/mlabtest/stdout.txt --stderr /tmp/mlabtest/stderr.txt
C="$HOME/Library/Containers/cz.m.lab/Data"
for i in $(seq 1 200); do
  sleep 5
  F=$(find "$C" "$HOME/Library/Application Support/cz.m.lab" -name report.json 2>/dev/null | head -1)
  [ -n "$F" ] && grep -q '"done":true' "$F" && break
  [ $i -gt 6 ] && ! pgrep -x MLAB >/dev/null && { echo "APLIKACE SPADLA NEBO SKONCILA"; break; }
  [ $i -eq 6 ] && screencapture -x out/screen.png
done
[ -n "$F" ] && cp "$(dirname "$F")"/* out/
cp ~/Library/Logs/DiagnosticReports/MLAB* out/ 2>/dev/null
cp /tmp/mlabtest/std*.txt out/ 2>/dev/null; tail -40 out/stderr.txt out/stdout.txt
python3 selftest/report.py
