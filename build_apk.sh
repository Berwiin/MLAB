#!/bin/bash
# Lokalni build MLAB.apk na Macu. Spust: bash build_apk.sh
set -e
cd "$(dirname "$0")"
if [ -z "$ANDROID_HOME" ] && [ ! -d "$HOME/Library/Android/sdk" ]; then
  echo "!! Chybi Android SDK. Nainstaluj Android Studio (https://developer.android.com/studio),"
  echo "   jednou ho spust, nech stahnout SDK a pak dej: flutter doctor --android-licenses"
  exit 1
fi
bash ci/android.sh
open -R MLAB.apk 2>/dev/null || true
