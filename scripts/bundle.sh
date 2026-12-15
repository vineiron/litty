#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="${1:-debug}"
SIGN_IDENTITY="${LITTY_SIGN_IDENTITY:--}"
OUT_DIR="${ROOT_DIR}/dist"
APP_BUNDLE="${OUT_DIR}/Litty.app"

if [[ "${CONFIG}" != "debug" && "${CONFIG}" != "release" ]]; then
    echo "Usage: $0 [debug|release]" >&2
    exit 1
fi

echo "==> Building Litty & LittyHelper (${CONFIG})..."
# shellcheck disable=SC2086
swift build ${LITTY_SPM_FLAGS:-} --package-path "${ROOT_DIR}" -c "${CONFIG}" --product Litty
# shellcheck disable=SC2086
swift build ${LITTY_SPM_FLAGS:-} --package-path "${ROOT_DIR}" -c "${CONFIG}" --product LittyHelper
# shellcheck disable=SC2086
BIN_DIR="$(swift build ${LITTY_SPM_FLAGS:-} --package-path "${ROOT_DIR}" -c "${CONFIG}" --show-bin-path)"

MAIN_BIN="${BIN_DIR}/Litty"
HELPER_BIN="${BIN_DIR}/LittyHelper"

echo "==> Assembling ${APP_BUNDLE} (with embedded SMAppService daemon)..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"
mkdir -p "${APP_BUNDLE}/Contents/Library/LaunchDaemons"

cp "${MAIN_BIN}" "${APP_BUNDLE}/Contents/MacOS/Litty"
cp "${HELPER_BIN}" "${APP_BUNDLE}/Contents/Resources/LittyHelper"
cp "${ROOT_DIR}/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
cp "${ROOT_DIR}/Resources/dev.litty.helper.plist" "${APP_BUNDLE}/Contents/Library/LaunchDaemons/dev.litty.helper.plist"
chmod +x "${APP_BUNDLE}/Contents/MacOS/Litty" "${APP_BUNDLE}/Contents/Resources/LittyHelper"

echo "==> Signing inside-out (identity: ${SIGN_IDENTITY})..."
if [[ "${SIGN_IDENTITY}" == "-" ]]; then
    codesign --force --sign - --identifier "dev.litty.helper" --entitlements "${ROOT_DIR}/Resources/LittyHelper.entitlements" "${APP_BUNDLE}/Contents/Resources/LittyHelper"
    codesign --force --sign - --identifier "dev.litty.app" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}/Contents/MacOS/Litty"
    codesign --force --sign - --identifier "dev.litty.app" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}"
else
    # Real Keychain certificate (local self-signed OR Developer ID): enables Hardened Runtime + SMAppService.
    EXTRA_FLAGS=()
    if [[ "${SIGN_IDENTITY}" == Developer\ ID* ]]; then
        EXTRA_FLAGS+=(--timestamp)
    fi
    codesign --force --options runtime "${EXTRA_FLAGS[@]}" --sign "${SIGN_IDENTITY}" --identifier "dev.litty.helper" --entitlements "${ROOT_DIR}/Resources/LittyHelper.entitlements" "${APP_BUNDLE}/Contents/Resources/LittyHelper"
    codesign --force --options runtime "${EXTRA_FLAGS[@]}" --sign "${SIGN_IDENTITY}" --identifier "dev.litty.app" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}/Contents/MacOS/Litty"
    codesign --force --options runtime "${EXTRA_FLAGS[@]}" --sign "${SIGN_IDENTITY}" --identifier "dev.litty.app" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}"
fi

echo "==> Built: ${APP_BUNDLE}"
