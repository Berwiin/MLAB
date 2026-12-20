#!/bin/bash
# Lokalni build MLAB pro macOS. Spust: bash build_macos.sh
set -e
cd "$(dirname "$0")"
bash ci/macos.sh
open -R MLAB-macOS.zip 2>/dev/null || true
