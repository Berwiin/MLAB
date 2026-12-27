#!/bin/bash
# zkousi se primo prenosny MLAB.exe, tak jak si ho lide stahnou
mkdir -p out win; cp MLAB.exe win/; ls -la win
# zbytky po zkusebnim spusteni pri sestaveni
find "$APPDATA" "$LOCALAPPDATA" -type d -name selftest -prune -exec rm -rf {} + 2>/dev/null
# pri padu ulozit vypis pameti
mkdir -p dumps
powershell -NoProfile -Command "\$k='HKLM:\\SOFTWARE\\Microsoft\\Windows\\Windows Error Reporting\\LocalDumps'; New-Item -Path \$k -Force | Out-Null; Set-ItemProperty \$k DumpFolder '$(cygpath -w "$PWD/dumps")'; Set-ItemProperty \$k DumpType 1 -Type DWord"
(cd win && ./MLAB.exe > ../out/stdout.txt 2>&1; echo "navratovy kod $?" >> ../out/stdout.txt) &
for i in $(seq 1 200); do
  sleep 5
  F=$(find "$APPDATA" "$LOCALAPPDATA" -name report.json -path '*selftest*' 2>/dev/null | head -1)
  [ -n "$F" ] && grep -q '"done":true' "$F" && break
  [ $i -gt 6 ] && ! tasklist | grep -qi MLAB.exe && { echo "APLIKACE SPADLA NEBO SKONCILA"; break; }
done
[ -n "$F" ] && cp "$(dirname "$F")"/* out/
tail -70 out/stdout.txt
powershell -NoProfile -Command "Get-WinEvent -FilterHashtable @{LogName='Application'; ProviderName='Application Error'} -MaxEvents 3 | Format-List TimeCreated,Message" 2>/dev/null
CDB=$(ls "/c/Program Files (x86)/Windows Kits/10/Debuggers/x64/cdb.exe" 2>/dev/null)
D=$(ls dumps/*.dmp 2>/dev/null | head -1)
[ -n "$CDB" ] && [ -n "$D" ] && "$CDB" -z "$(cygpath -w "$D")" -c ".ecxr; kn 40; lm; q" 2>&1 | grep -v "^ModLoad" | head -120
python selftest/report.py
