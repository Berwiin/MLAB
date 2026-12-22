#!/bin/bash
# Nepodepsane MLAB.ipa pro SideStore, FlareStore a podobne. Bezi na macOS.
source "$(dirname "$0")/common.sh"
make_platform ios

PL=ios/Runner/Info.plist
add() { /usr/libexec/PlistBuddy -c "Add :$1 string $2" "$PL" 2>/dev/null || /usr/libexec/PlistBuddy -c "Set :$1 $2" "$PL"; }
add NSPhotoLibraryUsageDescription "Výběr fotek a videí k úpravě. Choosing photos and videos to edit."
add NSPhotoLibraryAddUsageDescription "Uložení výsledků do Fotek. Saving results to Photos."
add NSCameraUsageDescription "Pořízení fotek a videí k úpravě. Taking photos and videos to edit."
add NSMicrophoneUsageDescription "Zvuk při natáčení videa. Sound while recording video."
add CFBundleDisplayName MLAB
add CFBundleName MLAB
perl -pi -e 's/PRODUCT_BUNDLE_IDENTIFIER = [^;]*RunnerTests;/PRODUCT_BUNDLE_IDENTIFIER = cz.m.lab.RunnerTests;/; s/IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/; s/PRODUCT_BUNDLE_IDENTIFIER = (?!cz\.m\.lab)[^;]*;/PRODUCT_BUNDLE_IDENTIFIER = cz.m.lab;/' ios/Runner.xcodeproj/project.pbxproj

flutter pub get
dart run flutter_launcher_icons -f pubspec.yaml
flutter build ios --config-only --release --no-codesign || true
if [ -f ios/Podfile ]; then
  perl -pi -e "s/^#?\s*platform :ios.*/platform :ios, '15.0'/" ios/Podfile
  (cd ios && pod install)
fi
if [ -n "$MLAB_SIMULATOR" ]; then
  # samokontrola v simulatoru (jen ladici build, jiny simulator neumi)
  flutter build ios --simulator --debug -t "$TARGET"
  exit 0
fi
flutter build ios --release --no-codesign -t "$TARGET"

rm -rf Payload MLAB.ipa
mkdir Payload
cp -R build/ios/iphoneos/Runner.app Payload/
xattr -cr Payload 2>/dev/null || true
find Payload -name '.DS_Store' -delete
# bez komprese, aby IPA precetl kazdy instalator
zip -qr -X -0 MLAB.ipa Payload
unzip -tq MLAB.ipa
rm -rf Payload
echo "Hotovo: MLAB.ipa"
