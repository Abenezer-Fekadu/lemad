#!/bin/bash
# Gets what the web app needs to read the text of a picture, and puts it next to the app, so that no picture and no
# request goes anywhere else. Large and not ours, so it is not in the repository. Run before "flutter build web".
set -euo pipefail
cd "$(dirname "$0")/../app/web"
[ -f ocr/done-1 ] && exit
rm -rf ocr
mkdir ocr
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# get <address> <sha256> <file in it> <name here> [...]
get() {
  curl -fsSL --retry 4 -o "$tmp/p.tgz" "https://registry.npmjs.org/$1"
  echo "$2  $tmp/p.tgz" | sha256sum -c --quiet
  shift 2
  while [ $# -gt 0 ]; do
    tar xzOf "$tmp/p.tgz" "package/$1" > "ocr/$2"
    shift 2
  done
}
get tesseract.js/-/tesseract.js-7.0.0.tgz 9a93bf51c3387f945d10a24bf8b3a4bf2e45c7c7161b8242aafbaf9d3c4b606a \
  dist/tesseract.min.js tesseract.min.js dist/worker.min.js worker.min.js LICENSE.md LICENSE-tesseract.txt
get tesseract.js-core/-/tesseract.js-core-7.0.0.tgz ba584355515eaff877552022853c0e71f2cb70466e759d1d6940484929718ee0 \
  tesseract-core-simd-lstm.wasm.js core.js
get @tesseract.js-data/eng/-/eng-1.0.0.tgz c9bddf2e2f0a214ac7918f3f4a3caf45e09ce8674fe26662ae7787ac8927f7bb \
  4.0.0_best_int/eng.traineddata.gz eng.traineddata.gz
get jsqr/-/jsqr-1.4.0.tgz b5299b37917a1fe7a8cab9dd5cc6b8accf82663add80abe5bf7761a921cc6602 \
  dist/jsQR.js jsQR.js LICENSE LICENSE-jsQR.txt
touch ocr/done-1
