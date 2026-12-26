#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]] || ! command -v xcodebuild >/dev/null 2>&1; then
  echo "Requires macOS with full Xcode installed. No iOS compiler is included." >&2
  exit 1
fi
if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Open Xcode and complete its first-launch setup before building." >&2
  exit 1
fi
ROOT="$PWD"
OUTPUT="$ROOT/dist"
DERIVED="$ROOT/build/DerivedData"
mkdir -p "$OUTPUT" "$DERIVED"
# Build for real iPhone hardware, not the simulator, without an Apple identity.
xcodebuild -project VideoGoLite.xcodeproj \
  -scheme VideoGoLite -configuration Release \
  -destination 'generic/platform=iOS' -sdk iphoneos \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  build

APP="$DERIVED/Build/Products/Release-iphoneos/VideoGoLite.app"
if [[ ! -d "$APP" || ! -x "$APP/VideoGoLite" ]]; then
  echo "Expected device application was not produced." >&2
  exit 1
fi
# IPA is intentionally unsigned. Personal signing must be applied by a supported
# sideloading tool before it can be installed.
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/Payload"
ditto "$APP" "$STAGE/Payload/VideoGoLite.app"
if [[ -f "$OUTPUT/VideoGoLite.ipa" ]]; then
  rm "$OUTPUT/VideoGoLite.ipa"
fi
(cd "$STAGE" && /usr/bin/zip -qry "$OUTPUT/VideoGoLite.ipa" Payload)
unzip -tq "$OUTPUT/VideoGoLite.ipa"
echo "Created unsigned IPA: $OUTPUT/VideoGoLite.ipa"
echo "Sign it with your Apple ID using a compatible sideloading tool before installing."
