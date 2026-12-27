#!/bin/bash
# MLAB.app pro macOS 13 a novejsi, zabaleny do MLAB-macOS.dmg. Bezi na macOS.
source "$(dirname "$0")/common.sh"
make_platform macos

perl -pi -e 's/^PRODUCT_NAME = .*/PRODUCT_NAME = MLAB/; s/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = cz.m.lab/' macos/Runner/Configs/AppInfo.xcconfig
PL=macos/Runner/Info.plist
/usr/libexec/PlistBuddy -c "Add :NSPhotoLibraryAddUsageDescription string Uložení výsledků do Fotek. Saving results to Photos." "$PL" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :NSPhotoLibraryUsageDescription string Výběr fotek k úpravě. Choosing photos to edit." "$PL" 2>/dev/null || true
# sandbox: otevirani souboru a ukladani do Fotek
for E in macos/Runner/DebugProfile.entitlements macos/Runner/Release.entitlements; do
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.files.user-selected.read-write bool true" "$E" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.files.downloads.read-write bool true" "$E" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.personal-information.photos-library bool true" "$E" 2>/dev/null || true
done
perl -pi -e 's/MACOSX_DEPLOYMENT_TARGET = [\d.]+;/MACOSX_DEPLOYMENT_TARGET = 13.0;/g' macos/Runner.xcodeproj/project.pbxproj

# okno na sirku: seznam vlevo, obrazek uprostred, nastaveni vpravo
python3 - <<'PY'
p = 'macos/Runner/MainFlutterWindow.swift'
s = open(p).read()
a = 'self.setFrame(windowFrame, display: true)'
if a in s and 'setContentSize' not in s:
    s = s.replace(a, a + '\n    self.setContentSize(NSSize(width: 1360, height: 840))\n    self.minSize = NSSize(width: 980, height: 640)\n    self.title = "MLAB"\n    self.center()')
    open(p, 'w').write(s)
PY

flutter pub get
dart run flutter_launcher_icons -f ci/icons/macos.yaml
if [ -f macos/Podfile ]; then
  perl -pi -e "s/^#?\s*platform :osx.*/platform :osx, '13.0'/" macos/Podfile
fi
flutter build macos --release -t "$TARGET"
APP=$(ls -d build/macos/Build/Products/Release/*.app | head -1)
# DMG: po otevreni je v okne MLAB a vedle zastupce slozky Aplikace
rm -f MLAB-macOS.dmg
python3 -m venv .dmgenv
.dmgenv/bin/pip install -q dmgbuild
.dmgenv/bin/dmgbuild -s ci/dmg/settings.py -D app="$APP" "MLAB" MLAB-macOS.dmg
rm -rf .dmgenv
hdiutil verify -quiet MLAB-macOS.dmg
# prenosna verze: jen samotna aplikace, spusti se odkudkoliv, treba z flashky
rm -f MLAB-macOS-portable.zip
ditto -c -k --keepParent "$APP" MLAB-macOS-portable.zip
echo "Hotovo: MLAB-macOS.dmg a MLAB-macOS-portable.zip ($APP)"
