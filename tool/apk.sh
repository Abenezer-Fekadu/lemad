#!/usr/bin/env bash
# Builds the signed APKs of a version in app/dist: lemad-<version>.apk for every phone, and a small
# lemad-<processor>-<version>.apk for each kind of processor. Needs LEMAD_KEYSTORE and LEMAD_KEYSTORE_PASSWORD.
set -euo pipefail
cd "$(dirname "$0")/../app"
: "${LEMAD_KEYSTORE:?}" "${LEMAD_KEYSTORE_PASSWORD:?}"
version=$(sed -nE 's/^version: *([0-9.]+)\+[0-9]+$/\1/p' pubspec.yaml)
[ -n "$version" ] || { echo "The version in pubspec.yaml must look like 1.2.3+4" >&2; exit 1; }

build() {
  # All of them have the same number, or Android would refuse to go from a small one to the one for every phone.
  flutter build apk --release --android-project-arg=force-version-code-ignoring-abi=true \
    --dart-define=LEMAD_VERSION="$version" --dart-define=LEMAD_REPO="${GITHUB_REPOSITORY:-Abenezer-Fekadu/lemad}" "$@"
}
built=build/app/outputs/flutter-apk
rm -rf dist
mkdir dist
build
cp "$built/app-release.apk" "dist/lemad-$version.apk"
build --split-per-abi
for processor in arm64-v8a armeabi-v7a x86_64; do
  cp "$built/app-$processor-release.apk" "dist/lemad-$processor-$version.apk"
done

tools=$(ls -d "${ANDROID_HOME:?}"/build-tools/* | sort -V | tail -1)
for f in dist/*.apk; do
  "$tools/apksigner" verify --print-certs "$f" | grep -o 'certificate SHA-256 digest: .*'
  "$tools/aapt2" dump badging "$f" | grep -E '^(package|native-code)' | sed 's/ platformBuild.*//'
done | tee dist/about.txt
# One key and one number for all.
[ "$(grep -o 'digest: .*' dist/about.txt | sort -u | wc -l)" = 1 ]
[ "$(grep -o "versionCode='[0-9]*'" dist/about.txt | sort -u | wc -l)" = 1 ]
grep -q 0827f9d3e5fcb23b40fa37d8e813c0c529b22bb4416ad02f5836a5ad1a7a6f10 dist/about.txt || {
  echo "This is not the key of the versions before, so Android would refuse the update" >&2; exit 1; }
rm dist/about.txt
ls -l dist
