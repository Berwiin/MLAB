#!/bin/bash
mkdir -p out
APP=build/ios/iphonesimulator/Runner.app
UDID=$(xcrun simctl list devices available -j | python3 -c "
import json,sys
d=json.load(sys.stdin)['devices']
c=[(k,x) for k in sorted(d) if 'iOS' in k for x in d[k] if x['name'].startswith('iPhone')]
p=[x for k,x in c if 'Pro Max' in x['name']] or [x for k,x in c]
print(p[-1]['udid'])")
xcrun simctl boot "$UDID"; xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP" || exit 1
xcrun simctl privacy "$UDID" grant photos cz.m.lab; xcrun simctl privacy "$UDID" grant photos-add cz.m.lab
xcrun simctl launch --console-pty "$UDID" cz.m.lab > out/console.txt 2>&1 &
sleep 5
DATA=$(xcrun simctl get_app_container "$UDID" cz.m.lab data)
for i in $(seq 1 240); do
  sleep 5
  F=$(find "$DATA" -name report.json | head -1)
  [ -n "$F" ] && grep -q '"done":true' "$F" && break
  [ $i -gt 8 ] && ! kill -0 %1 2>/dev/null && { echo "APLIKACE SPADLA"; break; }
done
xcrun simctl io "$UDID" screenshot out/screen.png
[ -n "$F" ] && cp "$(dirname "$F")"/* out/
cp ~/Library/Logs/DiagnosticReports/Runner* out/ 2>/dev/null
grep -v "^\s*$" out/console.txt | tail -60
python3 selftest/report.py
