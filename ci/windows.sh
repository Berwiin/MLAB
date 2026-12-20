#!/bin/bash
# MLAB.exe pro Windows 10 a 11, zabaleny do MLAB-Windows.zip. Bezi v Git Bash na Windows.
source "$(dirname "$0")/common.sh"
make_platform windows

perl -pi -e 's/set\(BINARY_NAME "[^"]*"\)/set(BINARY_NAME "MLAB")/' windows/CMakeLists.txt
perl -pi -e 's/L"dithr"/L"MLAB"/; s/Win32Window::Size size\(\d+, \d+\)/Win32Window::Size size(520, 980)/' windows/runner/main.cpp
perl -pi -e 's/"dithr"/"MLAB"/g; s/dithr\.exe/MLAB.exe/g' windows/runner/Runner.rc

flutter pub get
dart run flutter_launcher_icons -f flutter_launcher_icons-windows.yaml
flutter build windows --release
OUT=build/windows/x64/runner/Release
rm -f MLAB-Windows.zip
powershell -NoProfile -Command "Compress-Archive -Path '$OUT/*' -DestinationPath 'MLAB-Windows.zip' -Force"
echo "Hotovo: MLAB-Windows.zip"
