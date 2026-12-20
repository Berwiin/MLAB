#!/bin/bash
# Lokalni build MLAB.ipa na Macu. Spust: bash build_ipa.sh
set -e
cd "$(dirname "$0")"
bash ci/ios.sh
open -R MLAB.ipa 2>/dev/null || true
