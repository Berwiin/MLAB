#!/bin/bash
# MLAB.app pro macOS 11 a novejsi, zabaleny do MLAB-macOS.zip. Bezi na macOS.
source "$(dirname "$0")/common.sh"
make_platform macos

perl -pi -e 's/^PRODUCT_NAME = .*/PRODUCT_NAME = MLAB/; s/^PRODUCT_BUNDLE_IDENTIFIER = .*/PRODUCT_BUNDLE_IDENTIFIER = cz.m.lab/' macos/Runner/Configs/AppInfo.xcconfig
PL=macos/Runner/Info.plist
/usr/libexec/PlistBuddy -c "Add :NSPhotoLibraryAddUsageDescription string Uložení výsledků do Fotek" "$PL" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :NSPhotoLibraryUsageDescription string Výběr fotek k úpravě" "$PL" 2>/dev/null || true
# sandbox: otevirani souboru a ukladani do Fotek
for E in macos/Runner/DebugProfile.entitlements macos/Runner/Release.entitlements; do
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.files.user-selected.read-write bool true" "$E" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.files.downloads.read-write bool true" "$E" 2>/dev/null || true
  /usr/libexec/PlistBuddy -c "Add :com.apple.security.personal-information.photos-library bool true" "$E" 2>/dev/null || true
done
perl -pi -e 's/MACOSX_DEPLOYMENT_TARGET = 10\.\d+;/MACOSX_DEPLOYMENT_TARGET = 11.0;/g' macos/Runner.xcodeproj/project.pbxproj

flutter pub get
dart run flutter_launcher_icons -f flutter_launcher_icons-macos.yaml
if [ -f macos/Podfile ]; then
  perl -pi -e "s/^#?\s*platform :osx.*/platform :osx, '11.0'/" macos/Podfile
fi
flutter build macos --release
APP=$(ls -d build/macos/Build/Products/Release/*.app | head -1)
rm -f MLAB-macOS.zip
ditto -c -k --sequesterRsrc --keepParent "$APP" MLAB-macOS.zip
echo "Hotovo: MLAB-macOS.zip ($APP)"
