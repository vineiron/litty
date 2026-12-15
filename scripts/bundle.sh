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

echo "==> Building Litty (${CONFIG})..."
# shellcheck disable=SC2086
swift build ${LITTY_SPM_FLAGS:-} --package-path "${ROOT_DIR}" -c "${CONFIG}" --product Litty
# shellcheck disable=SC2086
BIN_DIR="$(swift build ${LITTY_SPM_FLAGS:-} --package-path "${ROOT_DIR}" -c "${CONFIG}" --show-bin-path)"
MAIN_BIN="${BIN_DIR}/Litty"

echo "==> Assembling ${APP_BUNDLE}..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${MAIN_BIN}" "${APP_BUNDLE}/Contents/MacOS/Litty"
cp "${ROOT_DIR}/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
chmod +x "${APP_BUNDLE}/Contents/MacOS/Litty"

echo "==> Signing Litty.app (identity: ${SIGN_IDENTITY})..."
if [[ "${SIGN_IDENTITY}" == "-" ]]; then
    codesign --force --sign - --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}/Contents/MacOS/Litty"
    codesign --force --sign - --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}"
else
    codesign --force --options runtime --timestamp --sign "${SIGN_IDENTITY}" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}/Contents/MacOS/Litty"
    codesign --force --options runtime --timestamp --sign "${SIGN_IDENTITY}" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}"
fi

echo "==> Built: ${APP_BUNDLE}"
