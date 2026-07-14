#!/bin/bash
#
# notarize.sh - build, Developer-ID sign, notarize, and staple QuickCrop
# so it opens with a plain double-click on any Mac (no Gatekeeper bypass).
#
# Usage:
#   ./notarize.sh            # clean Release build, then sign + notarize + staple
#   ./notarize.sh --no-build # reuse the already-built Release product
#
# One-time prerequisites:
#   - A "Developer ID Application" cert in the keychain (see README)
#   - A notarytool profile stored via `xcrun notarytool store-credentials` (see README)
#   - notarize.local.sh in this directory (gitignored, never committed) setting
#     IDENTITY + PROFILE for your own cert - copy notarize.local.sh.example to start

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LOCAL_CONFIG="$SCRIPT_DIR/notarize.local.sh"
if [[ ! -f "$LOCAL_CONFIG" ]]; then
  echo "ERROR: $LOCAL_CONFIG not found." >&2
  echo "Copy notarize.local.sh.example to notarize.local.sh and fill in your own signing identity/profile." >&2
  exit 1
fi
# shellcheck source=/dev/null
source "$LOCAL_CONFIG"
: "${IDENTITY:?IDENTITY not set in notarize.local.sh}"
: "${PROFILE:?PROFILE not set in notarize.local.sh}"

BUNDLE_ID="com.personal.quickcrop"
DERIVED="build/DerivedData"
BUILT_APP="$DERIVED/Build/Products/Release/QuickCrop.app"
DIST_APP="QuickCrop.app"          # signed app left at repo root
DIST_ZIP="QuickCrop.zip"          # final, sendable zip (notarized + stapled)
SUBMIT_ZIP="QuickCrop-submit.zip" # temp zip for the notary upload

cd "$SCRIPT_DIR"

# 1. Build (unless --no-build)
if [[ "${1:-}" != "--no-build" ]]; then
  echo "==> Building Release..."
  xcodebuild -project QuickCrop.xcodeproj -scheme QuickCrop \
    -configuration Release -derivedDataPath "$DERIVED" \
    build | tail -3
fi

[[ -d "$BUILT_APP" ]] || { echo "ERROR: ${BUILT_APP} not found - build first."; exit 1; }

# 2. Copy the built product to the repo root
echo "==> Staging ${DIST_APP} ..."
rm -rf "$DIST_APP"
ditto "$BUILT_APP" "$DIST_APP"

# 3. Sign with Developer ID, hardened runtime, secure timestamp.
#    --entitlements is required: a bare re-sign REPLACES the signature with one carrying
#    zero entitlements, silently stripping the App Sandbox from the shipped app (found in
#    the 2026-07-05 security audit). The checked-in entitlements file holds exactly the two
#    intended keys (app-sandbox + user-selected read/write) — do NOT use
#    --preserve-metadata=entitlements instead, which would carry the ad-hoc build's
#    get-task-allow into the Developer ID signature and fail notarization.
echo "==> Signing with Developer ID + hardened runtime + sandbox entitlements ..."
codesign --force --options runtime --timestamp \
  --entitlements QuickCrop/QuickCrop.entitlements \
  --sign "$IDENTITY" "$DIST_APP"
codesign --verify --strict --verbose=2 "$DIST_APP"

# 4. Zip and submit for notarization (waits for Apple's verdict)
echo "==> Submitting to Apple notary service (this can take a few minutes) ..."
rm -f "$SUBMIT_ZIP"
ditto -c -k --keepParent "$DIST_APP" "$SUBMIT_ZIP"
xcrun notarytool submit "$SUBMIT_ZIP" --keychain-profile "$PROFILE" --wait
rm -f "$SUBMIT_ZIP"

# 5. Staple the ticket so it works offline
echo "==> Stapling ticket ..."
xcrun stapler staple "$DIST_APP"

# 5b. Fix the modification date (ditto preserves the build's source mtimes,
#     so Finder otherwise shows a stale "Date Modified"). touch only changes
#     timestamps, not signed content, so the staple/signature stay valid.
echo "==> Refreshing modification date ..."
find "$DIST_APP" -exec touch {} +
touch "$DIST_APP"
mdimport "$DIST_APP" 2>/dev/null || true

# 6. Verify Gatekeeper now accepts it
echo "==> Gatekeeper assessment:"
spctl -a -vvv --type execute "$DIST_APP"

# 7. Package the sendable zip
echo "==> Packaging ${DIST_ZIP} ..."
rm -f "$DIST_ZIP"
ditto -c -k --keepParent "$DIST_APP" "$DIST_ZIP"

echo
echo "DONE. ${DIST_ZIP} is notarized + stapled - friends can double-click to open."
