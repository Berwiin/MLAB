#!/bin/bash
# MLAB.apk (podepsany ladicim klicem, jde rovnou nainstalovat).
source "$(dirname "$0")/common.sh"
make_platform android

for G in android/app/build.gradle.kts android/app/build.gradle; do
  [ -f "$G" ] || continue
  perl -pi -e 's/applicationId\s*=?\s*"[^"]*"/applicationId = "cz.m.lab"/' "$G"
  perl -pi -e 's/minSdk\s*=\s*flutter\.minSdkVersion/minSdk = 24/; s/minSdkVersion\s+flutter\.minSdkVersion/minSdkVersion 24/' "$G"
  if [[ "$G" == *.gradle ]]; then perl -pi -e 's/applicationId = "cz.m.lab"/applicationId "cz.m.lab"/' "$G"; fi
done
MF=android/app/src/main/AndroidManifest.xml
perl -pi -e 's/android:label="[^"]*"/android:label="MLAB"/' "$MF"
grep -q 'WRITE_EXTERNAL_STORAGE' "$MF" || perl -0pi -e 's/<application/<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29" \/>\n    <application android:requestLegacyExternalStorage="true"/' "$MF"

flutter pub get
dart run flutter_launcher_icons -f flutter_launcher_icons-android.yaml
flutter build apk --release
cp build/app/outputs/flutter-apk/app-release.apk MLAB.apk
echo "Hotovo: MLAB.apk"
