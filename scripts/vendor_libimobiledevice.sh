#!/usr/bin/env zsh
set -euo pipefail

# ==============================================================================
# Vendor & Relocate libimobiledevice (Plan A — Zero-Dependency Bundled dylibs)
# ==============================================================================
# Copies arm64 libimobiledevice + full non-system dylib dependency closure and
# C headers from Homebrew into MO/Vendor/libimobiledevice/, then rewrites all
# Mach-O install names to @rpath/<name> and @loader_path/<dep> so MO.app runs
# out-of-the-box on any Apple Silicon Mac without Homebrew or Xcode installed.
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
VENDOR_DIR="${PROJECT_DIR}/Vendor/libimobiledevice"
LIB_DIR="${VENDOR_DIR}/lib"
INC_DIR="${VENDOR_DIR}/include"

BREW_PREFIX="$(brew --prefix 2>/dev/null || echo /opt/homebrew)"
IMOBILE_PREFIX="$(brew --prefix libimobiledevice 2>/dev/null || echo "${BREW_PREFIX}/opt/libimobiledevice")"
PLIST_PREFIX="$(brew --prefix libplist 2>/dev/null || echo "${BREW_PREFIX}/opt/libplist")"
USBMUXD_PREFIX="$(brew --prefix libusbmuxd 2>/dev/null || echo "${BREW_PREFIX}/opt/libusbmuxd")"
GLUE_PREFIX="$(brew --prefix libimobiledevice-glue 2>/dev/null || echo "${BREW_PREFIX}/opt/libimobiledevice-glue")"

if [[ ! -d "${IMOBILE_PREFIX}/lib" ]]; then
    echo "✖ libimobiledevice not found at ${IMOBILE_PREFIX}. Run: brew install libimobiledevice" >&2
    exit 1
fi

echo "▶ Preparing ${VENDOR_DIR}..."
rm -rf "${VENDOR_DIR}"
mkdir -p "${LIB_DIR}" "${INC_DIR}"

# 1. Copy public C headers (libimobiledevice + plist)
cp -R "${IMOBILE_PREFIX}/include/libimobiledevice" "${INC_DIR}/"
cp -R "${PLIST_PREFIX}/include/plist" "${INC_DIR}/"
if [[ -d "${USBMUXD_PREFIX}/include" ]]; then
    cp -f "${USBMUXD_PREFIX}/include/"*.h "${INC_DIR}/" 2>/dev/null || true
fi
if [[ -d "${GLUE_PREFIX}/include/libimobiledevice-glue" ]]; then
    cp -R "${GLUE_PREFIX}/include/libimobiledevice-glue" "${INC_DIR}/"
fi

# 2. Recursively collect the exact non-system .dylib dependency closure
typeset -A VISITED
queue=()

# Seed root libraries (resolve symlinks to real versioned dylib filenames)
for seed in \
    "${IMOBILE_PREFIX}/lib/libimobiledevice-1.0.dylib" \
    "${PLIST_PREFIX}/lib/libplist-2.0.dylib" \
    "${USBMUXD_PREFIX}/lib/libusbmuxd-2.0.dylib" \
    "${GLUE_PREFIX}/lib/libimobiledevice-glue-1.0.dylib"; do
    if [[ -e "${seed}" ]]; then
        real_path="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${seed}")"
        queue+=("${real_path}")
    fi
done

while (( ${#queue[@]} > 0 )); do
    current="${queue[1]}"
    queue=("${queue[@]:1}")
    base="$(basename "${current}")"

    if [[ -n "${VISITED[${base}]:-}" ]]; then
        continue
    fi
    VISITED[${base}]="${current}"

    echo "  + Vendoring ${base}"
    cp -f "${current}" "${LIB_DIR}/${base}"
    chmod 755 "${LIB_DIR}/${base}"

    # Inspect Mach-O dependencies
    deps=("${(@f)$(otool -L "${current}" | tail -n +2 | awk '{print $1}')}")
    for dep in "${deps[@]}"; do
        [[ -z "${dep}" ]] && continue
        # Skip Apple system libraries
        if [[ "${dep}" == /usr/lib/* || "${dep}" == /System/* ]]; then
            continue
        fi
        dep_real=""
        if [[ "${dep}" == @loader_path/* || "${dep}" == @rpath/* ]]; then
            dep_name="$(basename "${dep}")"
            candidate="$(dirname "${current}")/${dep_name}"
            if [[ -e "${candidate}" ]]; then
                dep_real="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${candidate}")"
            else
                # Search Homebrew opt lib directories
                found="$(find "${BREW_PREFIX}/opt" -maxdepth 3 -name "${dep_name}" 2>/dev/null | head -n 1 || true)"
                if [[ -n "${found}" ]]; then
                    dep_real="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${found}")"
                fi
            fi
        elif [[ -e "${dep}" ]]; then
            dep_real="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${dep}")"
        fi

        if [[ -n "${dep_real}" ]]; then
            dep_base="$(basename "${dep_real}")"
            if [[ -z "${VISITED[${dep_base}]:-}" ]]; then
                queue+=("${dep_real}")
            fi
        fi
    done
done

# 3. Create unversioned linker symlinks for Xcode -limobiledevice-1.0 -lplist-2.0
for f in "${LIB_DIR}"/*.dylib; do
    base="$(basename "${f}")"
    if [[ "${base}" == libimobiledevice-1.0.*.dylib ]]; then
        ln -sf "${base}" "${LIB_DIR}/libimobiledevice-1.0.dylib"
    elif [[ "${base}" == libplist-2.0.*.dylib ]]; then
        ln -sf "${base}" "${LIB_DIR}/libplist-2.0.dylib"
    elif [[ "${base}" == libusbmuxd-2.0.*.dylib ]]; then
        ln -sf "${base}" "${LIB_DIR}/libusbmuxd-2.0.dylib"
    elif [[ "${base}" == libimobiledevice-glue-1.0.*.dylib ]]; then
        ln -sf "${base}" "${LIB_DIR}/libimobiledevice-glue-1.0.dylib"
    fi
done

# 4. Rewrite install_name (-id) to @rpath/<base> and all non-system deps to @loader_path/<real_base>
echo "▶ Rewriting Mach-O install names for zero-dependency portability..."
for f in "${LIB_DIR}"/*.dylib; do
    [[ -L "${f}" ]] && continue
    base="$(basename "${f}")"
    install_name_tool -id "@rpath/${base}" "${f}"

    deps=("${(@f)$(otool -L "${f}" | tail -n +2 | awk '{print $1}')}")
    for dep in "${deps[@]}"; do
        [[ -z "${dep}" ]] && continue
        if [[ "${dep}" == /usr/lib/* || "${dep}" == /System/* ]]; then
            continue
        fi
        dep_name="$(basename "${dep}")"
        # Resolve target filename inside LIB_DIR (handles e.g. libcrypto.4.dylib vs real name)
        target_name="${dep_name}"
        if [[ ! -f "${LIB_DIR}/${target_name}" && -e "${dep}" ]]; then
            target_name="$(basename "$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "${dep}")")"
        fi
        if [[ -f "${LIB_DIR}/${target_name}" ]]; then
            install_name_tool -change "${dep}" "@loader_path/${target_name}" "${f}"
        fi
    done
    # Refresh ad-hoc signature so local Debug/Xcode builds load cleanly on Apple Silicon
    codesign --force --sign - "${f}" >/dev/null 2>&1
done

# 5. Strict verification: ZERO /opt/homebrew or /usr/local paths allowed!
echo "▶ Verifying zero external Homebrew references..."
LEAKS=0
for f in "${LIB_DIR}"/*.dylib; do
    [[ -L "${f}" ]] && continue
    bad="$(otool -L "${f}" | tail -n +2 | grep -E '(/opt/homebrew|/usr/local)' || true)"
    if [[ -n "${bad}" ]]; then
        echo "✖ External path leak in ${f}:" >&2
        echo "${bad}" >&2
        LEAKS=1
    fi
done

if (( LEAKS != 0 )); then
    exit 1
fi

echo "✓ Vendored libimobiledevice cleanly to ${VENDOR_DIR}:"
ls -lh "${LIB_DIR}"
