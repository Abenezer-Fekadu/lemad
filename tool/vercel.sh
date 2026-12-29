#!/bin/bash
# Builds the web app on Vercel, which has no Flutter of its own. vercel.json calls it.
set -euo pipefail
cd "$(dirname "$0")/.."

flutter=$(sed -n 's/^  flutter: *[^0-9]*\([0-9.]*\).*/\1/p' app/pubspec.yaml | head -1)
version=$(sed -n 's/^version: *\([^+]*\).*/\1/p' app/pubspec.yaml)
sdk=${FLUTTER_DIR:-$HOME/flutter-$flutter}

[ -x "$sdk/bin/flutter" ] || git clone --quiet --depth 1 --branch "$flutter" https://github.com/flutter/flutter.git "$sdk"
git config --global --add safe.directory "$sdk"
export PATH="$sdk/bin:$PATH" CI=true

bash tool/ocr.sh
cd app
flutter build web --release --no-web-resources-cdn \
  --dart-define=LEMAD_VERSION="$version" \
  --dart-define=LEMAD_REPO="${VERCEL_GIT_REPO_OWNER:-Abenezer-Fekadu}/${VERCEL_GIT_REPO_SLUG:-lemad}"
