#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHANNEL="${1:-dev}"
OUT_DIR="${ROOT_DIR}/dist"

case "${CHANNEL}" in
    dev|debug)
        CHANNEL="dev"
        CONFIG="debug"
        APP_NAME="Litty Dev.app"
        APP_ID="dev.litty.app.dev"
        HELPER_ID="dev.litty.helper.dev"
        INFO_PLIST="${ROOT_DIR}/Resources/Info.dev.plist"
        HELPER_PLIST="${ROOT_DIR}/Resources/dev.litty.helper.dev.plist"
        HELPER_PLIST_NAME="dev.litty.helper.dev.plist"
        ;;
    prod|release)
        CHANNEL="prod"
        CONFIG="release"
        APP_NAME="Litty.app"
        APP_ID="dev.litty.app"
        HELPER_ID="dev.litty.helper"
        INFO_PLIST="${ROOT_DIR}/Resources/Info.plist"
        HELPER_PLIST="${ROOT_DIR}/Resources/dev.litty.helper.plist"
        HELPER_PLIST_NAME="dev.litty.helper.plist"
        ;;
    *)
        echo "Usage: $0 [dev|prod]" >&2
        exit 1
        ;;
esac

APP_BUNDLE="${OUT_DIR}/${APP_NAME}"

# Resolve code-signing identity:
# 1. Explicit LITTY_SIGN_IDENTITY env var wins.
# 2. Otherwise auto-detect Developer ID (prod) or Apple Development cert in Keychain.
# 3. Fall back cleanly to ad-hoc "-" (works in sandbox/CI/open-source builds without certs).
SIGN_IDENTITY="${LITTY_SIGN_IDENTITY:-}"
IS_DEVELOPER_ID=false
if [[ "${SIGN_IDENTITY}" == Developer\ ID* ]]; then
    IS_DEVELOPER_ID=true
fi
if [[ -z "${SIGN_IDENTITY}" ]]; then
    IDENTITIES="$(security find-identity -v -p codesigning 2>/dev/null || true)"
    if [[ "${CHANNEL}" == "prod" ]]; then
        SIGN_IDENTITY="$(echo "${IDENTITIES}" | grep "Developer ID Application" | head -n 1 | awk '{print $2}' || true)"
        if [[ -n "${SIGN_IDENTITY}" ]]; then
            IS_DEVELOPER_ID=true
        fi
    fi
    if [[ -z "${SIGN_IDENTITY}" ]]; then
        SIGN_IDENTITY="$(echo "${IDENTITIES}" | grep "Apple Development" | head -n 1 | awk '{print $2}' || true)"
    fi
    if [[ -z "${SIGN_IDENTITY}" ]]; then
        SIGN_IDENTITY="$(echo "${IDENTITIES}" | grep -E '^[[:space:]]*[0-9]+\)' | head -n 1 | awk '{print $2}' || true)"
    fi
    if [[ -z "${SIGN_IDENTITY}" ]]; then
        SIGN_IDENTITY="-"
    fi
fi

echo "==> Building Litty & LittyHelper [channel=${CHANNEL}, config=${CONFIG}]..."
# shellcheck disable=SC2086
swift build ${LITTY_SPM_FLAGS:-} --package-path "${ROOT_DIR}" -c "${CONFIG}" --product Litty
# shellcheck disable=SC2086
swift build ${LITTY_SPM_FLAGS:-} --package-path "${ROOT_DIR}" -c "${CONFIG}" --product LittyHelper
# shellcheck disable=SC2086
BIN_DIR="$(swift build ${LITTY_SPM_FLAGS:-} --package-path "${ROOT_DIR}" -c "${CONFIG}" --show-bin-path)"

MAIN_BIN="${BIN_DIR}/Litty"
HELPER_BIN="${BIN_DIR}/LittyHelper"

echo "==> Assembling ${APP_BUNDLE} (${APP_ID} + ${HELPER_ID})..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"
mkdir -p "${APP_BUNDLE}/Contents/Library/LaunchDaemons"

cp "${MAIN_BIN}" "${APP_BUNDLE}/Contents/MacOS/Litty"
cp "${HELPER_BIN}" "${APP_BUNDLE}/Contents/Resources/LittyHelper"
if [[ -f "${ROOT_DIR}/Resources/AppIcon.icns" ]]; then
    cp "${ROOT_DIR}/Resources/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
fi
cp "${INFO_PLIST}" "${APP_BUNDLE}/Contents/Info.plist"
cp "${HELPER_PLIST}" "${APP_BUNDLE}/Contents/Library/LaunchDaemons/${HELPER_PLIST_NAME}"
chmod +x "${APP_BUNDLE}/Contents/MacOS/Litty" "${APP_BUNDLE}/Contents/Resources/LittyHelper"

echo "==> Signing inside-out (identity: ${SIGN_IDENTITY})..."
if [[ "${SIGN_IDENTITY}" == "-" ]]; then
    codesign --force --sign - --identifier "${HELPER_ID}" --entitlements "${ROOT_DIR}/Resources/LittyHelper.entitlements" "${APP_BUNDLE}/Contents/Resources/LittyHelper"
    codesign --force --sign - --identifier "${APP_ID}" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}/Contents/MacOS/Litty"
    codesign --force --sign - --identifier "${APP_ID}" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}"
else
    EXTRA_FLAGS=()
    if [[ "${IS_DEVELOPER_ID}" == "true" ]]; then
        EXTRA_FLAGS+=(--timestamp)
    fi
    codesign --force --options runtime ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --sign "${SIGN_IDENTITY}" --identifier "${HELPER_ID}" --entitlements "${ROOT_DIR}/Resources/LittyHelper.entitlements" "${APP_BUNDLE}/Contents/Resources/LittyHelper"
    codesign --force --options runtime ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --sign "${SIGN_IDENTITY}" --identifier "${APP_ID}" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}/Contents/MacOS/Litty"
    codesign --force --options runtime ${EXTRA_FLAGS[@]+"${EXTRA_FLAGS[@]}"} --sign "${SIGN_IDENTITY}" --identifier "${APP_ID}" --entitlements "${ROOT_DIR}/Resources/Litty.entitlements" "${APP_BUNDLE}"
fi

echo "==> Built: ${APP_BUNDLE}"
