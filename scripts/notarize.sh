#!/usr/bin/env bash
set -euo pipefail

# Build, Developer ID sign, Apple-notarize, and staple a distributable Litty release (.dmg + .zip).
#
# Prerequisites (one-time setup on a machine with a paid Apple Developer ID Application cert):
#   xcrun notarytool store-credentials "litty-notary" \
#       --apple-id "you@example.com" \
#       --team-id "YOUR_TEAM_ID" \
#       --password "app-specific-password"
#
# Usage:
#   LITTY_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
#   LITTY_NOTARY_PROFILE="litty-notary" \
#   ./scripts/notarize.sh

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${DIST_DIR}/Litty.app"
NOTARY_PROFILE="${LITTY_NOTARY_PROFILE:-litty-notary}"

if [[ -z "${LITTY_SIGN_IDENTITY:-}" ]]; then
    LITTY_SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application" | head -n 1 | awk -F'"' '{print $2}' || true)"
fi

if [[ -z "${LITTY_SIGN_IDENTITY:-}" ]]; then
    echo "Error: No 'Developer ID Application' certificate found in Keychain." >&2
    echo "Set LITTY_SIGN_IDENTITY=\"Developer ID Application: ...\" and re-run." >&2
    exit 1
fi

export LITTY_SIGN_IDENTITY

echo "==> 1/5 Building & signing Release Litty.app..."
"${ROOT_DIR}/scripts/bundle.sh" prod

echo "==> 2/5 Verifying strict code signature & Hardened Runtime..."
codesign --verify --deep --strict --verbose=2 "${APP_BUNDLE}"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${APP_BUNDLE}/Contents/Info.plist")"
ZIP_PATH="${DIST_DIR}/Litty-${VERSION}-macOS.zip"
DMG_PATH="${DIST_DIR}/Litty-${VERSION}-macOS.dmg"
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT

echo "==> 3/5 Packaging ${ZIP_PATH} for Apple Notarization..."
rm -f "${ZIP_PATH}" "${DMG_PATH}"
ditto -c -k --keepParent "${APP_BUNDLE}" "${ZIP_PATH}"

echo "==> 4/5 Submitting to Apple notarytool (profile: ${NOTARY_PROFILE})..."
xcrun notarytool submit "${ZIP_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait

echo "==> 5/5 Stapling ticket & creating signed DMG..."
xcrun stapler staple "${APP_BUNDLE}"
xcrun stapler validate "${APP_BUNDLE}"

# Refresh distributable zip with the stapled ticket embedded
rm -f "${ZIP_PATH}"
ditto -c -k --keepParent "${APP_BUNDLE}" "${ZIP_PATH}"

# Build drag-to-Applications DMG
ditto "${APP_BUNDLE}" "${STAGE_DIR}/Litty.app"
ln -s /Applications "${STAGE_DIR}/Applications"
hdiutil create \
    -volname "Litty ${VERSION}" \
    -srcfolder "${STAGE_DIR}" \
    -ov -format UDZO \
    "${DMG_PATH}"

codesign --force --timestamp --sign "${LITTY_SIGN_IDENTITY}" "${DMG_PATH}"
xcrun notarytool submit "${DMG_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait
xcrun stapler staple "${DMG_PATH}"

echo "==> Verifying Gatekeeper acceptance..."
spctl --assess --type execute -vvv "${APP_BUNDLE}"

echo "==> Release ready:"
echo "    ${APP_BUNDLE}"
echo "    ${ZIP_PATH}"
echo "    ${DMG_PATH}"
