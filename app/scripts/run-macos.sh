#!/bin/bash
# Uygulamayı Mac'te çalıştırır: telefona kurmadan, saatle Bluetooth üzerinden denemek için.
# İlk açılışta macOS Bluetooth izni ister.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter run -d macos "$@"
