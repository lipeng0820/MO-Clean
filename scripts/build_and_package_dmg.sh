#!/usr/bin/env zsh
set -euo pipefail

# ==============================================================================
# MO-Clean（摸可零）Release Build, Apple Code Signing, Notarization & DMG Packager
# ==============================================================================
# Usage:
#   ./scripts/build_and_package_dmg.sh
#
# Optional Environment Variables:
#   SIGN_IDENTITY   - Explicit codesign identity (default: auto-detect Developer ID Application,
#                     then Apple Development, otherwise ad-hoc "-" with clear warning)
#   TEAM_ID         - Apple Developer Team ID (auto-extracted from certificate if omitted)
#   NOTARY_PROFILE  - Keychain profile name created via `xcrun notarytool store-credentials`
#   ARCH            - Target arch (default: arm64)
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_DIR}"

APP_NAME="MO"
DIST_NAME="MO-Clean"
ARCH="${ARCH:-arm64}"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${PROJECT_DIR}/Resources/Info.plist")"
BUILD_DIR="${PROJECT_DIR}/build"
DIST_DIR="${PROJECT_DIR}/dist"
STAGE_DIR="${DIST_DIR}/.dmg_stage"
APP_PATH="${BUILD_DIR}/Build/Products/Release/${APP_NAME}.app"
DMG_NAME="${DIST_NAME}-${VERSION}-${ARCH}.dmg"
DMG_PATH="${DIST_DIR}/${DMG_NAME}"
TMP_DMG_PATH="${DIST_DIR}/${DIST_NAME}-${VERSION}-${ARCH}-rw.dmg"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

echo "▶ Project : ${PROJECT_DIR}"
echo "▶ Product : ${DIST_NAME} (${APP_NAME}.app) v${VERSION} [${ARCH}]"

# 1. Resolve signing identity
SIGN_IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "${SIGN_IDENTITY}" ]]; then
    DEV_ID_LINE="$(security find-identity -v -p codesigning 2>/dev/null | grep 'Developer ID Application:' | head -n 1 || true)"
    APPLE_DEV_LINE="$(security find-identity -v -p codesigning 2>/dev/null | grep 'Apple Development:' | head -n 1 || true)"
    if [[ -n "${DEV_ID_LINE}" ]]; then
        SIGN_IDENTITY="$(echo "${DEV_ID_LINE}" | sed -E 's/.*"([^"]+)".*/\1/')"
        echo "▶ Signing : Auto-detected Developer ID -> ${SIGN_IDENTITY}"
    elif [[ -n "${APPLE_DEV_LINE}" ]]; then
        SIGN_IDENTITY="$(echo "${APPLE_DEV_LINE}" | sed -E 's/.*"([^"]+)".*/\1/')"
        echo "▶ Signing : Auto-detected Apple Development -> ${SIGN_IDENTITY}"
    else
        SIGN_IDENTITY="-"
        echo "⚠ Signing : No Apple Developer certificate found in Keychain; falling back to ad-hoc ('-')."
    fi
else
    echo "▶ Signing : Using specified identity -> ${SIGN_IDENTITY}"
fi

# Extract Team ID from certificate subject "(XXXXXXXXXX)" when not explicitly set
TEAM_ID="${TEAM_ID:-}"
if [[ -z "${TEAM_ID}" && "${SIGN_IDENTITY}" != "-" ]]; then
    TEAM_ID="$(echo "${SIGN_IDENTITY}" | sed -nE 's/.*\(([A-Z0-9]{10})\)$/\1/p')"
fi

# 2. Build Release .app via xcodebuild
echo "▶ Building Release binary..."
XCODE_ARGS=(
    -project "${PROJECT_DIR}/MO.xcodeproj"
    -scheme "${APP_NAME}"
    -configuration Release
    -arch "${ARCH}"
    -derivedDataPath "${BUILD_DIR}"
)

if [[ "${SIGN_IDENTITY}" != "-" ]]; then
    XCODE_ARGS+=(
        "CODE_SIGN_STYLE=Manual"
        "CODE_SIGN_IDENTITY=${SIGN_IDENTITY}"
        "ENABLE_HARDENED_RUNTIME=YES"
        "OTHER_CODE_SIGN_FLAGS=--timestamp"
    )
    if [[ -n "${TEAM_ID}" ]]; then
        XCODE_ARGS+=("DEVELOPMENT_TEAM=${TEAM_ID}")
    fi
else
    XCODE_ARGS+=(
        "CODE_SIGN_STYLE=Manual"
        "CODE_SIGN_IDENTITY=-"
        "ENABLE_HARDENED_RUNTIME=NO"
    )
fi

"${DEVELOPER_DIR}/usr/bin/xcodebuild" "${XCODE_ARGS[@]}" build

if [[ ! -d "${APP_PATH}" ]]; then
    echo "✖ Build output not found at ${APP_PATH}" >&2
    exit 1
fi

# 3. Re-sign cleanly with hardened runtime + verify signature
if [[ "${SIGN_IDENTITY}" != "-" ]]; then
    echo "▶ Signing ${APP_NAME}.app with hardened runtime & secure timestamp..."
    /usr/bin/codesign --force --deep --options runtime --timestamp \
        --entitlements "${PROJECT_DIR}/Resources/MO.entitlements" \
        --sign "${SIGN_IDENTITY}" \
        "${APP_PATH}"
fi

echo "▶ Verifying code signature..."
/usr/bin/codesign --verify --deep --strict --verbose=2 "${APP_PATH}"
/usr/bin/codesign -dvv "${APP_PATH}" 2>&1 | grep -E '(Authority|TeamIdentifier|Identifier|Signature|Timestamp|Runtime)' || true

# 4. Stage polished DMG layout (MO.app + Applications symlink)
echo "▶ Staging DMG contents..."
rm -rf "${STAGE_DIR}" "${TMP_DMG_PATH}" "${DMG_PATH}"
mkdir -p "${STAGE_DIR}"
cp -R "${APP_PATH}" "${STAGE_DIR}/${APP_NAME}.app"
ln -s /Applications "${STAGE_DIR}/Applications"
cp "${PROJECT_DIR}/ReleaseNote.md" "${STAGE_DIR}/ReleaseNote.md"

echo "▶ Creating compressed UDZO disk image..."
/usr/bin/hdiutil create \
    -volname "${DIST_NAME} ${VERSION}" \
    -srcfolder "${STAGE_DIR}" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "${DMG_PATH}"

rm -rf "${STAGE_DIR}"

# 5. Sign DMG when using an Apple Developer certificate
if [[ "${SIGN_IDENTITY}" != "-" ]]; then
    echo "▶ Signing DMG with ${SIGN_IDENTITY}..."
    /usr/bin/codesign --force --timestamp --sign "${SIGN_IDENTITY}" "${DMG_PATH}"
    /usr/bin/codesign --verify --verbose=2 "${DMG_PATH}"
fi

# 6. Optional Apple Notarization + Stapling
if [[ -n "${NOTARY_PROFILE:-}" && "${SIGN_IDENTITY}" == Developer\ ID\ Application:* ]]; then
    echo "▶ Submitting DMG to Apple Notary Service (profile: ${NOTARY_PROFILE})..."
    xcrun notarytool submit "${DMG_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait
    echo "▶ Stapling notarization ticket..."
    xcrun stapler staple "${DMG_PATH}"
    xcrun stapler validate "${DMG_PATH}"
fi

# 7. Output SHA-256 & summary
SHA256="$(/usr/bin/shasum -a 256 "${DMG_PATH}" | awk '{print $1}')"
SIZE_HUMAN="$(du -sh "${DMG_PATH}" | awk '{print $1}')"
echo ""
echo "=============================================================================="
echo "✓ Packaged : ${DMG_PATH}"
echo "✓ Size     : ${SIZE_HUMAN}"
echo "✓ Signing  : ${SIGN_IDENTITY}"
echo "✓ SHA-256  : ${SHA256}"
echo "=============================================================================="
