#!/bin/bash
# MLAB.exe pro Windows 10 a 11 jako jeden soubor. Bezi v Git Bash na Windows.
source "$(dirname "$0")/common.sh"
make_platform windows

perl -pi -e 's/set\(BINARY_NAME "[^"]*"\)/set(BINARY_NAME "MLAB")/' windows/CMakeLists.txt
perl -pi -e 's/L"dithr"/L"MLAB"/; s/Win32Window::Size size\(\d+, \d+\)/Win32Window::Size size(1360, 840)/' windows/runner/main.cpp
perl -pi -e 's/"dithr"/"MLAB"/g; s/dithr\.exe/MLAB.exe/g' windows/runner/Runner.rc

# okno nejde zmensit pod velikost, kam se vejdou vsechny panely
python - <<'PY'
p = 'windows/runner/win32_window.cpp'
s = open(p, encoding='utf-8').read()
a = '    case WM_DPICHANGED: {'
assert a in s
if 'WM_GETMINMAXINFO' not in s:
    s = s.replace(a, '''    case WM_GETMINMAXINFO: {
      HMONITOR monitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
      double scale = FlutterDesktopGetDpiForMonitor(monitor) / 96.0;
      auto info = reinterpret_cast<MINMAXINFO*>(lparam);
      info->ptMinTrackSize.x = static_cast<LONG>(980 * scale);
      info->ptMinTrackSize.y = static_cast<LONG>(640 * scale);
      return 0;
    }
''' + a, 1)
    open(p, 'w', encoding='utf-8').write(s)
PY

flutter pub get
dart run flutter_launcher_icons -f ci/icons/windows.yaml
flutter build windows --release -t "$TARGET"
OUT=build/windows/x64/runner/Release

# knihovny Visual C++: bez nich by se MLAB na cistych Windows nespustil
CRT=$(ls -d "/c/Program Files"*"/Microsoft Visual Studio"/*/*/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT 2>/dev/null | sort -V | tail -1)
for D in msvcp140.dll msvcp140_1.dll msvcp140_2.dll vcruntime140.dll vcruntime140_1.dll; do
  if [ -n "$CRT" ] && [ -f "$CRT/$D" ]; then cp "$CRT/$D" "$OUT/"; else cp "/c/Windows/System32/$D" "$OUT/"; fi
done

# jeden soubor MLAB.exe, nic kolem
VERSION=$(grep -m1 '^version:' pubspec.yaml | sed -E 's/version: *([0-9.]+).*/\1/')
NSIS="/c/Program Files (x86)/NSIS/makensis.exe"
[ -f "$NSIS" ] || choco install nsis -y --no-progress
rm -f MLAB.exe
MSYS2_ARG_CONV_EXCL='*' "$NSIS" -V2 "-DVERSION=$VERSION" "-DDIR=$(cygpath -w "$PWD/$OUT")" \
  "-DICON=$(cygpath -w "$PWD/windows/runner/resources/app_icon.ico")" "-DOUT=$(cygpath -w "$PWD/MLAB.exe")" "$(cygpath -w "$PWD/ci/portable.nsi")"

# zkouska: spusti se, bezi a po zavreni po sobe uklidi
./MLAB.exe &
ok=0
for i in $(seq 30); do
  sleep 1
  D=$(ls -d "$(cygpath "$TEMP")"/ns*.tmp/MLAB 2>/dev/null | head -1 || true)
  if [ -n "$D" ] && [ "$(tasklist | grep -ci '^MLAB.exe')" -ge 2 ]; then ok=1; break; fi
done
[ $ok = 1 ] || { echo "MLAB.exe se nespustilo"; tasklist | grep -i mlab || true; exit 1; }
sleep 5
[ "$(tasklist | grep -ci '^MLAB.exe')" -ge 2 ] || { echo "MLAB.exe hned skoncilo"; exit 1; }
powershell -NoProfile -Command "Get-Process MLAB | Where-Object { \$_.Path -like '*ns*.tmp*' } | Stop-Process -Force"
sleep 5
if [ -d "$D" ]; then echo "docasna slozka zustala: $D"; exit 1; fi
ls -la MLAB.exe
echo "Hotovo: MLAB.exe"
