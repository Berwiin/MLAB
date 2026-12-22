#!/bin/bash
# Spolecne kroky pro vsechny platformy. Pouziti: source ci/common.sh
set -e
cd "$(dirname "${BASH_SOURCE[0]}")/.."

# co se stavi: aplikace, nebo samokontrola (selftest/main.dart)
TARGET="${MLAB_TARGET:-lib/main.dart}"

# vytvori slozku platformy (v repozitari neni, generuje se pri buildu)
make_platform() {
  flutter create . --platforms="$1" --org cz.m --project-name dithr
  rm -f test/widget_test.dart
}

run_tests() {
  flutter test test/engine_test.dart
}
