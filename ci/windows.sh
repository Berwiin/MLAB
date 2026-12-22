#!/bin/bash
# MLAB.exe pro Windows 10 a 11, zabaleny do MLAB-Windows.zip. Bezi v Git Bash na Windows.
source "$(dirname "$0")/common.sh"
make_platform windows

perl -pi -e 's/set\(BINARY_NAME "[^"]*"\)/set(BINARY_NAME "MLAB")/' windows/CMakeLists.txt
perl -pi -e 's/L"dithr"/L"MLAB"/; s/Win32Window::Size size\(\d+, \d+\)/Win32Window::Size size(1080, 700)/' windows/runner/main.cpp
perl -pi -e 's/"dithr"/"MLAB"/g; s/dithr\.exe/MLAB.exe/g' windows/runner/Runner.rc

flutter pub get
dart run flutter_launcher_icons -f ci/icons/windows.yaml
flutter build windows --release -t "$TARGET"
OUT=build/windows/x64/runner/Release

# knihovny Visual C++: bez nich by se MLAB na cistych Windows nespustil
CRT=$(ls -d "/c/Program Files"*"/Microsoft Visual Studio"/*/*/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT 2>/dev/null | sort -V | tail -1)
for D in msvcp140.dll msvcp140_1.dll msvcp140_2.dll vcruntime140.dll vcruntime140_1.dll; do
  if [ -n "$CRT" ] && [ -f "$CRT/$D" ]; then cp "$CRT/$D" "$OUT/"; else cp "/c/Windows/System32/$D" "$OUT/"; fi
done

rm -f MLAB-Windows.zip
if command -v 7z >/dev/null; then
  (cd "$OUT" && 7z a -tzip -mx=7 -bso0 "$OLDPWD/MLAB-Windows.zip" .)
else
  powershell -NoProfile -Command "Compress-Archive -Path '$OUT/*' -DestinationPath 'MLAB-Windows.zip' -Force"
fi
echo "Hotovo: MLAB-Windows.zip"
