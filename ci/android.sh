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

# starsi pluginy (flutter_quick_video_encoder) maji moc nizke compileSdk: vsem knihovnam nastavit 36
RG=android/build.gradle.kts
if [ -f "$RG" ] && ! grep -q 'MLAB_COMPILE_SDK' "$RG"; then
  BLOCK='// MLAB_COMPILE_SDK
subprojects {
    afterEvaluate {
        extensions.findByType(com.android.build.api.dsl.LibraryExtension::class.java)?.let {
            it.compileSdk = 36
            it.lint.checkReleaseBuilds = false
            it.lint.abortOnError = false
        }
    }
}
'
  if grep -q 'evaluationDependsOn' "$RG"; then
    perl -0pi -e 's/subprojects \{\s*project\.evaluationDependsOn/'"$(printf '%s' "$BLOCK" | perl -pe 's/\//\\\//g; s/\n/\\n/g')"'subprojects {\n    project.evaluationDependsOn/' "$RG"
  else
    printf '%s\n' "$BLOCK" | cat - "$RG" > "$RG.tmp" && mv "$RG.tmp" "$RG"
  fi
fi
RG=android/build.gradle
if [ -f "$RG" ] && ! grep -q 'MLAB_COMPILE_SDK' "$RG"; then
  printf '%s\n' '// MLAB_COMPILE_SDK' 'subprojects {' '    afterEvaluate { p ->' '        if (p.plugins.hasPlugin("com.android.library")) { p.android.compileSdk = 36 }' '    }' '}' | cat - "$RG" > "$RG.tmp" && mv "$RG.tmp" "$RG"
fi

# stejny podpis u kazdeho vydani, jinak by Android odmitl aktualizaci
mkdir -p "$HOME/.android"
if [ -n "$CI" ] || [ ! -f "$HOME/.android/debug.keystore" ]; then
  cp ci/android_key/debug.keystore "$HOME/.android/debug.keystore"
fi

flutter pub get
dart run flutter_launcher_icons -f ci/icons/android.yaml
# pri vypadku site jeden dalsi pokus
flutter build apk --release -t "$TARGET" || { sleep 30; flutter build apk --release -t "$TARGET"; }
cp build/app/outputs/flutter-apk/app-release.apk MLAB.apk
echo "Hotovo: MLAB.apk"
