#!/usr/bin/env zsh
set -euo pipefail

# ==============================================================================
# MO-Clean（摩可灵）Release Build, Apple Code Signing, Notarization & Styled DMG
# ==============================================================================
# Features:
#   - Compiles Release MO.app (arm64) with Developer ID + Hardened Runtime
#   - Renders ReleaseNote.md -> Liquid Glass standalone ReleaseNote.html
#   - Builds Retina multi-res DMG background (760x444 @1x + 1520x888 @2x TIFF)
#   - Sets custom MO Volume Icon (.VolumeIcon.icns) & Finder window icon layout
#   - Signs DMG, submits to Apple Notary Service, staples ticket & verifies Gatekeeper
#   - Applies custom MO icon to local .dmg file (preserving verified signature & SHA-256)
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${PROJECT_DIR}"

APP_NAME="MO"
DIST_NAME="MO-Clean"
ARCH="${ARCH:-arm64}"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${PROJECT_DIR}/Resources/Info.plist")"
VOL_NAME="${DIST_NAME} ${VERSION}"
BUILD_DIR="${PROJECT_DIR}/build"
DIST_DIR="${PROJECT_DIR}/dist"
STAGE_DIR="${DIST_DIR}/.dmg_stage"
APP_PATH="${BUILD_DIR}/Build/Products/Release/${APP_NAME}.app"
DMG_NAME="${DIST_NAME}-${VERSION}-${ARCH}.dmg"
DMG_PATH="${DIST_DIR}/${DMG_NAME}"
TMP_DMG_PATH="${DIST_DIR}/${DIST_NAME}-${VERSION}-${ARCH}-rw.dmg"
BG_SOURCE="${PROJECT_DIR}/Resources/DMG/dmg_background_source.png"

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

# 3. Re-sign nested dylibs inside-out + sign main .app with hardened runtime & verify signature
if [[ "${SIGN_IDENTITY}" != "-" ]]; then
    if [[ -d "${APP_PATH}/Contents/Frameworks" ]]; then
        echo "▶ Signing bundled Frameworks dylibs inside-out..."
        for dylib in "${APP_PATH}/Contents/Frameworks/"*.dylib; do
            [[ -f "${dylib}" ]] || continue
            /usr/bin/codesign --force --options runtime --timestamp \
                --sign "${SIGN_IDENTITY}" \
                "${dylib}"
        done
    fi
    echo "▶ Signing ${APP_NAME}.app with hardened runtime & secure timestamp..."
    /usr/bin/codesign --force --options runtime --timestamp \
        --entitlements "${PROJECT_DIR}/Resources/MO.entitlements" \
        --sign "${SIGN_IDENTITY}" \
        "${APP_PATH}"
fi

echo "▶ Verifying app code signature..."
/usr/bin/codesign --verify --deep --strict --verbose=2 "${APP_PATH}"
/usr/bin/codesign -dvv "${APP_PATH}" 2>&1 | grep -E '(Authority|TeamIdentifier|Identifier|Signature|Timestamp|Runtime)' || true

# 4. Prepare staged DMG contents (MO.app + Applications + ReleaseNote.html + Retina background)
echo "▶ Preparing styled DMG contents..."
rm -rf "${STAGE_DIR}" "${TMP_DMG_PATH}" "${DMG_PATH}"
mkdir -p "${STAGE_DIR}/.background"

cp -R "${APP_PATH}" "${STAGE_DIR}/${APP_NAME}.app"
ln -s /Applications "${STAGE_DIR}/Applications"

# Render parsed Markdown -> standalone Apple Liquid Glass ReleaseNote.html
python3 "${SCRIPT_DIR}/render_release_notes_html.py" \
    "${PROJECT_DIR}/ReleaseNote.md" \
    "${STAGE_DIR}/ReleaseNote.html" \
    "${VERSION}"

# Render Retina multi-resolution DMG background TIFF
if [[ -f "${BG_SOURCE}" ]]; then
    python3 "${SCRIPT_DIR}/render_dmg_background.py" \
        "${BG_SOURCE}" \
        "${STAGE_DIR}/.background/background.tiff" \
        "${VERSION}"
fi

# Detach any stale volume with the same name
if [[ -d "/Volumes/${VOL_NAME}" ]]; then
    /usr/bin/hdiutil detach "/Volumes/${VOL_NAME}" -force >/dev/null 2>&1 || true
fi

# 5. Create Read-Write UDRW DMG with generous headroom for .DS_Store & .VolumeIcon.icns
STAGE_MB="$(du -sm "${STAGE_DIR}" | awk '{print $1}')"
RW_SIZE_MB="$((STAGE_MB + 32))"
echo "▶ Creating writable staging disk image (${RW_SIZE_MB} MB)..."
/usr/bin/hdiutil create \
    -volname "${VOL_NAME}" \
    -srcfolder "${STAGE_DIR}" \
    -size "${RW_SIZE_MB}m" \
    -fs HFS+ \
    -fsargs "-c c=64,a=16,e=16" \
    -format UDRW \
    -ov \
    "${TMP_DMG_PATH}"

# Mount writable DMG and configure custom Volume Icon + Finder visual layout
echo "▶ Mounting writable DMG to apply custom icon & Finder layout..."
ATTACH_OUTPUT="$(/usr/bin/hdiutil attach -readwrite -noverify -noautoopen "${TMP_DMG_PATH}")"
DEVICE="$(echo "${ATTACH_OUTPUT}" | grep -E '^/dev/' | head -n 1 | awk '{print $1}')"
MOUNT_DIR="$(echo "${ATTACH_OUTPUT}" | grep '/Volumes/' | head -n 1 | sed -E 's/^.*(\/Volumes\/.*)$/\1/')"
echo "  Device: ${DEVICE} | Mount: ${MOUNT_DIR}"

cleanup_mount() {
    if [[ -n "${DEVICE:-}" ]]; then
        /usr/bin/hdiutil detach "${DEVICE}" -force >/dev/null 2>&1 || true
    fi
}
trap cleanup_mount EXIT

# Apply MO's custom AppIcon as the DMG Volume Icon (.VolumeIcon.icns)
APP_ICNS="${APP_PATH}/Contents/Resources/AppIcon.icns"
if [[ -f "${APP_ICNS}" ]]; then
    cp "${APP_ICNS}" "${MOUNT_DIR}/.VolumeIcon.icns"
    /usr/bin/SetFile -c icnC "${MOUNT_DIR}/.VolumeIcon.icns"
    /usr/bin/SetFile -a V "${MOUNT_DIR}/.VolumeIcon.icns"
    /usr/bin/SetFile -a C "${MOUNT_DIR}"
    echo "  ✓ Applied custom Volume Icon (.VolumeIcon.icns)"
fi

if [[ -d "${MOUNT_DIR}/.background" ]]; then
    /usr/bin/SetFile -a V "${MOUNT_DIR}/.background"
fi

# Configure Finder window bounds, icon positions, and Retina background via AppleScript
echo "▶ Styling Finder DMG window layout..."
/usr/bin/osascript <<OSA
tell application "Finder"
    tell disk "${VOL_NAME}"
        open
        delay 1
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {140, 120, 900, 592}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 92
        set text size of viewOptions to 12
        try
            set background picture of viewOptions to file ".background:background.tiff"
        end try
        set position of item "${APP_NAME}.app" of container window to {158, 186}
        set position of item "Applications" of container window to {602, 186}
        set position of item "ReleaseNote.html" of container window to {380, 360}
        update without registering applications
        delay 2
        close
    end tell
end tell
OSA

# Remove Spotlight/fsevents clutter inside writable DMG before finalizing
rm -rf "${MOUNT_DIR}/.fseventsd" "${MOUNT_DIR}/.Trashes" 2>/dev/null || true
sync
sleep 1

echo "▶ Detaching writable DMG..."
/usr/bin/hdiutil detach "${DEVICE}"
trap - EXIT

# 6. Convert UDRW -> Compressed Read-Only UDZO DMG
echo "▶ Converting to compressed UDZO disk image..."
/usr/bin/hdiutil convert "${TMP_DMG_PATH}" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -ov \
    -o "${DMG_PATH}"

rm -rf "${STAGE_DIR}" "${TMP_DMG_PATH}"

# 7. Sign DMG when using an Apple Developer certificate
if [[ "${SIGN_IDENTITY}" != "-" ]]; then
    echo "▶ Signing DMG with ${SIGN_IDENTITY}..."
    /usr/bin/codesign --force --timestamp --sign "${SIGN_IDENTITY}" "${DMG_PATH}"
    /usr/bin/codesign --verify --verbose=2 "${DMG_PATH}"
fi

# 8. Optional Apple Notarization + Stapling
if [[ -n "${NOTARY_PROFILE:-}" && "${SIGN_IDENTITY}" == Developer\ ID\ Application:* ]]; then
    echo "▶ Submitting DMG to Apple Notary Service (profile: ${NOTARY_PROFILE})..."
    xcrun notarytool submit "${DMG_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait
    echo "▶ Stapling notarization ticket..."
    xcrun stapler staple "${DMG_PATH}"
    xcrun stapler validate "${DMG_PATH}"
fi

# 9. Apply MO's custom icon to the local .dmg file itself (and confirm signature & Gatekeeper remain 100% valid!)
if [[ -f "${APP_ICNS}" ]]; then
    echo "▶ Applying MO custom icon to local .dmg file..."
    /usr/bin/swift -e '
import AppKit
let args = CommandLine.arguments
guard args.count == 3, let img = NSImage(contentsOfFile: args[1]) else { exit(1) }
NSWorkspace.shared.setIcon(img, forFile: args[2], options: [])
' "${APP_ICNS}" "${DMG_PATH}" || true

    if [[ "${SIGN_IDENTITY}" != "-" ]]; then
        if ! /usr/bin/codesign --verify --verbose=2 "${DMG_PATH}" >/dev/null 2>&1; then
            echo "⚠ Removing local .dmg xattr icon to preserve strict codesign integrity (Volume Icon inside DMG stays intact)."
            /usr/bin/xattr -d com.apple.ResourceFork "${DMG_PATH}" 2>/dev/null || true
            /usr/bin/xattr -d com.apple.FinderInfo "${DMG_PATH}" 2>/dev/null || true
            /usr/bin/codesign --verify --verbose=2 "${DMG_PATH}"
        else
            echo "  ✓ Local .dmg custom file icon verified compatible with codesign"
        fi
    fi
fi

# 10. Gatekeeper verify + SHA-256 summary
if [[ "${SIGN_IDENTITY}" == Developer\ ID\ Application:* ]]; then
    /usr/sbin/spctl --assess -vv --type open --context context:primary-signature "${DMG_PATH}" 2>&1 || true
fi

SHA256="$(/usr/bin/shasum -a 256 "${DMG_PATH}" | awk '{print $1}')"
SIZE_HUMAN="$(du -sh "${DMG_PATH}" | awk '{print $1}')"
echo ""
echo "=============================================================================="
echo "✓ Packaged : ${DMG_PATH}"
echo "✓ Size     : ${SIZE_HUMAN}"
echo "✓ Signing  : ${SIGN_IDENTITY}"
echo "✓ SHA-256  : ${SHA256}"
echo "=============================================================================="
