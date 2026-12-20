#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
INSTALL_DIR="${LITTY_INSTALL_DIR:-/Applications}"
TARGET_APP="${INSTALL_DIR}/Litty.app"
BUILT_APP="${ROOT_DIR}/dist/Litty.app"
LAUNCH_AFTER=true

for arg in "$@"; do
    case "${arg}" in
        --no-launch)
            LAUNCH_AFTER=false
            ;;
        -h|--help)
            cat <<'EOF'
Usage: ./scripts/install.sh [--no-launch]

Builds a Release Litty.app bundle (auto-detecting your Keychain Code Signing
certificate), cleanly quits any running Litty instance, installs to
/Applications/Litty.app (or $LITTY_INSTALL_DIR), cleans dist/, and launches Litty.
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: ${arg}" >&2
            exit 1
            ;;
    esac
done

inspect_signing_identity() {
    local app_path="$1"
    local info
    info="$(codesign -dvv "${app_path}" 2>&1 || true)"
    if echo "${info}" | grep -q "^Signature=adhoc"; then
        echo "adhoc"
        return
    fi
    local authority
    authority="$(echo "${info}" | awk -F= '/^Authority=/{print $2; exit}')"
    if [[ -n "${authority}" ]]; then
        echo "${authority}"
    else
        echo "unsigned"
    fi
}

OLD_IDENTITY=""
if [[ -d "${TARGET_APP}" ]]; then
    OLD_IDENTITY="$(inspect_signing_identity "${TARGET_APP}")"
fi

"${ROOT_DIR}/scripts/bundle.sh" prod

if [[ ! -d "${BUILT_APP}" ]]; then
    echo "Error: expected built bundle at ${BUILT_APP}" >&2
    exit 1
fi

NEW_IDENTITY="$(inspect_signing_identity "${BUILT_APP}")"

TARGET_BIN="${TARGET_APP}/Contents/MacOS/Litty"

if pgrep -f "^${TARGET_BIN}" >/dev/null 2>&1; then
    echo "==> Quitting running Litty cleanly..."
    osascript -e 'tell application id "dev.litty.app" to quit' >/dev/null 2>&1 || true
    for _ in $(seq 1 20); do
        if ! pgrep -f "^${TARGET_BIN}" >/dev/null 2>&1; then
            break
        fi
        sleep 0.25
    done
    if pgrep -f "^${TARGET_BIN}" >/dev/null 2>&1; then
        echo "Warning: Litty did not exit within 5s; forcing quit before replacing bundle." >&2
        pkill -f "^${TARGET_BIN}" || true
        sleep 0.5
    fi
fi

if [[ ! -d "${INSTALL_DIR}" ]]; then
    mkdir -p "${INSTALL_DIR}"
fi
if [[ ! -w "${INSTALL_DIR}" ]]; then
    echo "Error: cannot write to ${INSTALL_DIR}. Re-run with LITTY_INSTALL_DIR=\"\$HOME/Applications\" or sudo." >&2
    exit 1
fi

echo "==> Installing to ${TARGET_APP}..."
rm -rf "${TARGET_APP}"
ditto "${BUILT_APP}" "${TARGET_APP}"
rm -rf "${ROOT_DIR}/dist"

echo ""
if [[ "${NEW_IDENTITY}" == "adhoc" || "${NEW_IDENTITY}" == "unsigned" ]]; then
    echo "Installed ad-hoc build (Workspace tools ready)."
    echo "To unlock Hardware Controls (Battery Cap, Fans, Lid-Closed Awake):"
    echo "  1. Open Keychain Access -> Certificate Assistant -> Create a Certificate"
    echo "  2. Name it (e.g. Litty Local), set Certificate Type to Code Signing, click Create"
    echo "  3. Re-run ./scripts/install.sh (auto-detects your new certificate)"
else
    echo "Installed signed build (${NEW_IDENTITY}) - full Hardware Controls enabled."
fi

if [[ -n "${OLD_IDENTITY}" && "${OLD_IDENTITY}" != "${NEW_IDENTITY}" ]]; then
    echo ""
    echo "Note: Signing identity changed (${OLD_IDENTITY} -> ${NEW_IDENTITY})."
    echo "macOS may ask you to re-grant Accessibility and Screen Recording once."
    echo "Future upgrades with the same certificate preserve all permissions automatically."
fi

if [[ "${LAUNCH_AFTER}" == "true" ]]; then
    echo "==> Launching ${TARGET_APP}..."
    open "${TARGET_APP}"
fi
