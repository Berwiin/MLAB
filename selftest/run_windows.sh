#!/bin/bash
mkdir -p out win
powershell -NoProfile -Command "Expand-Archive -Path MLAB-Windows.zip -DestinationPath win -Force"
ls win | head -40
(cd win && ./MLAB.exe > ../out/stdout.txt 2>&1) &
for i in $(seq 1 200); do
  sleep 5
  F=$(find "$APPDATA" "$LOCALAPPDATA" -name report.json -path '*selftest*' 2>/dev/null | head -1)
  [ -n "$F" ] && grep -q '"done":true' "$F" && break
  [ $i -gt 6 ] && ! tasklist | grep -qi MLAB.exe && { echo "APLIKACE SPADLA NEBO SKONCILA"; break; }
done
[ -n "$F" ] && cp "$(dirname "$F")"/* out/
tail -40 out/stdout.txt
python selftest/report.py
