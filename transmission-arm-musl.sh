#!/bin/sh
################################################################################
# transmission-arm-musl.sh
#
# Copyright (C) 2025 Richard Elwell
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#
################################################################################

main() {
PKG_ROOT=transmission

#BUILD_TRANSMISSION_VERSION="3.00"
#PKG_ROOT_RELEASE=3
#PKG_TARGET_VARIANT=

BUILD_TRANSMISSION_VERSION="4.1.4+bundled_third_party"
PKG_ROOT_RELEASE=2
PKG_TARGET_VARIANT=

#BUILD_TRANSMISSION_VERSION="4.1.4+system_third_party"
#PKG_ROOT_RELEASE=1
#PKG_TARGET_VARIANT=

if contains "${BUILD_TRANSMISSION_VERSION}" "3.00"; then
    PKG_ROOT_VERSION="3.00"
elif contains "${BUILD_TRANSMISSION_VERSION}" "4.1.4"; then
    PKG_ROOT_VERSION="4.1.4"
else
    echo "Unknown version to build Transmission (${BUILD_TRANSMISSION_VERSION})"
    return 1
fi

SRC_ROOT="${CROSSBUILD_DIR}/src/${PKG_ROOT}/${TARGET}"
STAGE_DIR="${CROSSBUILD_DIR}/stage/${PKG_ROOT}"
PACKAGER_NAME="${PKG_ROOT}_${PKG_ROOT_VERSION}-${PKG_ROOT_RELEASE}_${PKG_TARGET_CPU}${PKG_TARGET_VARIANT}"
PACKAGER_ROOT="${CROSSBUILD_DIR}/packager/${PKG_ROOT}/${PACKAGER_NAME}"
PACKAGER_TOPDIR="${PACKAGER_ROOT}/${PKG_ROOT}-${PKG_ROOT_VERSION}"
PORTABLE_DIR="/tmp/portable-${PKG_ROOT}"
SYSROOT_PORTABLE_DIR="${SYSROOT}/tmp/portable-${PKG_ROOT}"
PREFIX_PORTABLE_DIR="${SYSROOT_PORTABLE_DIR}"

check_dependencies

restore_shared_libraries

install_build_environment

download_and_compile

create_install_package

return 0
} #END main()

################################################################################
# Create install package
#
create_install_package() {

rm -rf "${PACKAGER_ROOT}"
mkdir -p "${PACKAGER_TOPDIR}/bin"
mkdir -p "${PACKAGER_TOPDIR}/share"
cp -p "${PREFIX}/bin/natpmpc" "${PACKAGER_TOPDIR}/bin/"
cp -p "${PREFIX}/bin/transmission-cli" "${PACKAGER_TOPDIR}/bin/"
cp -p "${PREFIX}/bin/transmission-create" "${PACKAGER_TOPDIR}/bin/"
cp -p "${PREFIX}/bin/transmission-daemon" "${PACKAGER_TOPDIR}/bin/"
cp -p "${PREFIX}/bin/transmission-edit" "${PACKAGER_TOPDIR}/bin/"
cp -p "${PREFIX}/bin/transmission-remote" "${PACKAGER_TOPDIR}/bin/"
cp -p "${PREFIX}/bin/transmission-show" "${PACKAGER_TOPDIR}/bin/"
cp -a "${PREFIX}/share/transmission" "${PACKAGER_TOPDIR}/share/"
add_items_to_install_package "${PREFIX}/bin/transmission-daemon"

return 0
} #END create_install_package()

################################################################################
# CMake toolchain file
#
create_cmake_toolchain_file() {
mkdir -p "${SRC_ROOT}"

# CMAKE options
CMAKE_BUILD_TYPE="RelWithDebInfo"
CMAKE_VERBOSE_MAKEFILE="YES"
CMAKE_C_FLAGS="${CFLAGS}"
CMAKE_CXX_FLAGS="${CXXFLAGS}"
CMAKE_LD_FLAGS="${LDFLAGS}"
CMAKE_CPP_FLAGS="${CPPFLAGS}"

{
    printf '%s\n' "# toolchain.cmake"
    printf '%s\n' "set(CMAKE_SYSTEM_NAME Linux)"
    printf '%s\n' "set(CMAKE_SYSTEM_PROCESSOR arm)"
    printf '%s\n' ""
    printf '%s\n' "# Cross-compiler"
    printf '%s\n' "set(CMAKE_C_COMPILER \"${CROSSBUILD_DIR}/bin/${CC}\")"
    printf '%s\n' "set(CMAKE_CXX_COMPILER \"${CROSSBUILD_DIR}/bin/${CXX}\")"
    printf '%s\n' "set(CMAKE_AR \"${CROSSBUILD_DIR}/bin/${AR}\")"
    printf '%s\n' "set(CMAKE_RANLIB \"${CROSSBUILD_DIR}/bin/${RANLIB}\")"
    printf '%s\n' "set(CMAKE_STRIP \"${CROSSBUILD_DIR}/bin/${STRIP}\")"
    printf '%s\n' ""
#    printf '%s\n' "# Optional: sysroot"
#    printf '%s\n' "set(CMAKE_SYSROOT \"${SYSROOT}\")"
    printf '%s\n' ""
#    printf '%s\n' "# Avoid picking host libraries"
#    printf '%s\n' "set(CMAKE_FIND_ROOT_PATH \"${PREFIX}\")"
    printf '%s\n' ""
#    printf '%s\n' "# Tell CMake to search only in sysroot"
#    printf '%s\n' "set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)"
#    printf '%s\n' "set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)"
#    printf '%s\n' "set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)"
    printf '%s\n' ""
#    printf '%s\n' "set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY) # critical for skipping warning probes"
#    printf '%s\n' ""
    printf '%s\n' "set(CMAKE_C_STANDARD 11)"
    printf '%s\n' "set(CMAKE_CXX_STANDARD 17)"
    printf '%s\n' ""
} >"${SRC_ROOT}/arm-musl.toolchain.cmake"

return 0
} #END create_cmake_toolchain_file()

################################################################################
# Host dependencies
#
check_dependencies()
( # BEGIN sub-shell
    set +x
    install_dependencies || return 1
    return 0
) # END sub-shell

prompt_install_choice()
{
    echo
    echo "Host dependencies are missing or outdated."
    echo "Choose an action:"
    echo "  [y] Install now"
    echo "  [n] Do not install (abort build)"
    echo

    printf "Selection [y/n]: "
    read -r choice

    case "$choice" in
        y|Y)
            return 0
            ;;
        n|N)
            return 1
            ;;
        *)
            echo "Invalid selection."
            return 1
            ;;
    esac
}

install_dependencies()
{
    # List each package and optional minimum version.
    # Example: "build-essential 12.9"

    dependencies="
build-essential
binutils
bison
flex
texinfo
gawk
perl
patch
file
wget
curl
git
tar
libgmp-dev
libmpfr-dev
libmpc-dev
libisl-dev
zlib1g-dev
cmake
libexpat1-dev
texinfo
"

    to_install=""

    echo "[*] Checking dependencies..."

    for entry in $dependencies; do
        pkg=$entry
        min_version=""

        if installed_version=$(dpkg-query -W -f='${Version}' "$pkg" 2>/dev/null); then
            if [ -n "$min_version" ]; then
                if dpkg --compare-versions "$installed_version" ge "$min_version"; then
                    echo "[*] $pkg $installed_version is OK."
                else
                    echo "[*] $pkg $installed_version is too old (min $min_version)."
                    to_install="$to_install $pkg"
                fi
            else
                echo "[*] $pkg is installed."
            fi
        else
            echo "[*] $pkg is missing."
            to_install="$to_install $pkg"
        fi
    done

    if [ -z "$to_install" ]; then
        echo "[*] All dependencies satisfied."
        return 0
    fi

    if ! prompt_install_choice; then
        return 1
    fi

    echo "[*] Installing dependencies:$to_install"

    sudo apt-get update || return 1

    # Intentional word splitting: package names contain no whitespace.
    # shellcheck disable=SC2086
    sudo apt-get install -y $to_install || return 1

    return 0
}

################################################################################
# CMake toolchain file
#
create_cmake_toolchain_file() {
mkdir -p "${SRC_ROOT}"

# CMAKE options
CMAKE_BUILD_TYPE="RelWithDebInfo"
CMAKE_VERBOSE_MAKEFILE="YES"
CMAKE_C_FLAGS="${CFLAGS}"
CMAKE_CXX_FLAGS="${CXXFLAGS}"
CMAKE_LD_FLAGS="${LDFLAGS}"
CMAKE_CPP_FLAGS="${CPPFLAGS}"

{
    printf '%s\n' "# toolchain.cmake"
    printf '%s\n' "set(CMAKE_SYSTEM_NAME Linux)"
    printf '%s\n' "set(CMAKE_SYSTEM_PROCESSOR arm)"
    printf '%s\n' ""
    printf '%s\n' "# Cross-compiler"
    printf '%s\n' "set(CMAKE_C_COMPILER \"${CROSSBUILD_DIR}/bin/${CC}\")"
    printf '%s\n' "set(CMAKE_CXX_COMPILER \"${CROSSBUILD_DIR}/bin/${CXX}\")"
    printf '%s\n' "set(CMAKE_AR \"${CROSSBUILD_DIR}/bin/${AR}\")"
    printf '%s\n' "set(CMAKE_RANLIB \"${CROSSBUILD_DIR}/bin/${RANLIB}\")"
    printf '%s\n' "set(CMAKE_STRIP \"${CROSSBUILD_DIR}/bin/${STRIP}\")"
    printf '%s\n' ""
#    printf '%s\n' "# Optional: sysroot"
#    printf '%s\n' "set(CMAKE_SYSROOT \"${SYSROOT}\")"
    printf '%s\n' ""
#    printf '%s\n' "# Avoid picking host libraries"
#    printf '%s\n' "set(CMAKE_FIND_ROOT_PATH \"${PREFIX}\")"
    printf '%s\n' ""
#    printf '%s\n' "# Tell CMake to search only in sysroot"
#    printf '%s\n' "set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)"
#    printf '%s\n' "set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)"
#    printf '%s\n' "set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)"
    printf '%s\n' ""
#    printf '%s\n' "set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY) # critical for skipping warning probes"
#    printf '%s\n' ""
    printf '%s\n' "set(CMAKE_C_STANDARD 11)"
    printf '%s\n' "set(CMAKE_CXX_STANDARD 17)"
    printf '%s\n' ""
} >"${SRC_ROOT}/arm-musl.toolchain.cmake"

return 0
} #END create_cmake_toolchain_file()

################################################################################
# Helpers

# If autoconf/configure fails due to missing libraries or undefined symbols, you
# immediately see all undefined references without having to manually search config.log
handle_configure_error()
( # BEGIN sub-shell
    set +x
    local rc=$1
    local config_log_file="$2"

    if [ -z "${config_log_file}" ] || [ ! -f "${config_log_file}" ]; then
        config_log_file="config.log"
    fi

    #grep -R --include="config.log" --color=always "undefined reference" .
    #find . -name "config.log" -exec grep -H "undefined reference" {} \;
    #find . -name "config.log" -exec grep -H -E "undefined reference|can't load library|unrecognized command-line option|No such file or directory" {} \;
    find . -name "config.log" -exec grep -H -E "undefined reference|can't load library|unrecognized command-line option" {} \;

    # Force failure if rc is zero, since error was detected
    [ "${rc}" -eq 0 ] && return 1

    return ${rc}
) # END sub-shell

linux_headers_version_at_least()
{
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1
    [ -n "$3" ] || return 1
    [ -n "$4" ] || return 1

    local header="$1"
    local required_major="$2"
    local required_minor="$3"
    local required_patch="$4"

    local code major minor patch

    [ -r "$header" ] || return 2

    code=$(awk '$1 == "#define" && $2 == "LINUX_VERSION_CODE" {print $3; exit}' "$header")

    [ -n "$code" ] || return 2

    major=$((code / 65536))
    minor=$(((code / 256) % 256))
    patch=$((code % 256))

    if [ "$major" -gt "$required_major" ]; then return 0; fi
    if [ "$major" -lt "$required_major" ]; then return 1; fi

    if [ "$minor" -gt "$required_minor" ]; then return 0; fi
    if [ "$minor" -lt "$required_minor" ]; then return 1; fi

    [ "$patch" -ge "$required_patch" ]
}

################################################################################
# Package management

# new files:       rw-r--r-- (644)
# new directories: rwxr-xr-x (755)
umask 022

sign_file()
( # BEGIN sub-shell
    [ -n "$1" ]            || return 1

    local target_path="$1"
    local option="$2"
    local sum_path="$(readlink -f "${target_path}").sum"
    local target_file="$(basename -- "${target_path}")"
    local target_file_hash=""
    local temp_path=""
    local now_localtime=""

    if [ ! -f "${target_path}" ]; then
        echo "ERROR: File not found: ${target_path}"
        return 1
    fi

    if [ -z "${option}" ]; then
        target_file_hash="$(sha256sum "${target_path}" | awk '{print $1}')"
    elif [ "${option}" = "full_extract" ]; then
        target_file_hash="$(hash_archive "${target_path}")"
    elif [ "${option}" = "xz_extract" ]; then
        target_file_hash="$(xz -dc "${target_path}" | sha256sum | awk '{print $1}')"
    else
        return 1
    fi

    now_localtime="$(date '+%Y-%m-%d %H:%M:%S %Z %z')"

    cleanup() { rm -f "${temp_path}"; }
    trap 'cleanup; exit 130' INT
    trap 'cleanup; exit 143' TERM
    trap 'cleanup' EXIT
    temp_path=$(mktemp "${sum_path}.XXXXXX")
    {
        #printf '%s released %s\n' "${target_file}" "${now_localtime}"
        #printf '\n'
        #printf 'SHA256: %s\n' "${target_file_hash}"
        #printf '\n'
        printf '%s  %s\n' "${target_file_hash}" "${target_file}"
    } >"${temp_path}" || return 1
    chmod --reference="${target_path}" "${temp_path}" || return 1
    touch -r "${target_path}" "${temp_path}" || return 1
    mv -f "${temp_path}" "${sum_path}" || return 1
    trap - EXIT INT TERM

    return 0
) # END sub-shell

hash_dir()
( # BEGIN sub-shell
    [ -n "$1" ] || return 1

    dir_path="$1"

    cleanup() { :; }
    trap 'cleanup; exit 130' INT
    trap 'cleanup; exit 143' TERM
    trap 'cleanup' EXIT
    cd "${dir_path}" || return 1
    (
        find ./ -type f | sort | while IFS= read -r f; do
            set +x
            echo "${f}"        # include the path
            cat "${f}"         # include the contents
        done
    ) | sha256sum | awk '{print $1}'

    return 0
) # END sub-shell

hash_archive()
( # BEGIN sub-shell
    [ -n "$1" ] || return 1

    source_path="$1"
    target_dir="$(dirname "${source_path}")"
    target_file="$(basename "${source_path}")"

    cd "${target_dir}" || return 1

    cleanup() { rm -rf "${dir_tmp}"; }
    trap 'cleanup; exit 130' INT
    trap 'cleanup; exit 143' TERM
    trap 'cleanup' EXIT
    dir_tmp=$(mktemp -d "${target_file}.XXXXXX")
    mkdir -p "${dir_tmp}"
    if ! extract_package "${source_path}" "${dir_tmp}" >/dev/null 2>&1; then
        return 1
    else
        hash_dir "${dir_tmp}"
    fi

    return 0
) # END sub-shell

# Checksum verification for downloaded file
verify_hash() {
    [ -n "$1" ] || return 1

    local source_path="$1"
    local expected="$2"
    local option="$3"
    local actual=""
    local sum_path="$(readlink -f "${source_path}").sum"
    local line=""

    if [ ! -f "${source_path}" ]; then
        echo "ERROR: File not found: ${source_path}"
        return 1
    fi

    if [ -z "${option}" ]; then
        # hash the compressed binary archive itself
        actual="$(sha256sum "${source_path}" | awk '{print $1}')"
    elif [ "${option}" = "full_extract" ]; then
        # hash the data inside the compressed binary archive
        actual="$(hash_archive "${source_path}")"
    elif [ "${option}" = "xz_extract" ]; then
        # hash the data, file names, directory names, timestamps, permissions, and
        # tar internal structures. this method is not as "future-proof" for archiving
        # Github repos because it is possible that the tar internal structures
        # could change over time as the tar implementations evolve.
        actual="$(xz -dc "${source_path}" | sha256sum | awk '{print $1}')"
    else
        return 1
    fi

    if [ -z "${expected}" ]; then
        if [ ! -f "${sum_path}" ]; then
            echo "ERROR: Signature file not found: ${sum_path}"
            return 1
        else
            IFS= read -r line <"${sum_path}" || return 1
            expected=${line%%[[:space:]]*}
            if [ -z "${expected}" ]; then
                echo "ERROR: Bad signature file: ${sum_path}"
                return 1
            fi
        fi
    fi

    if [ "${actual}" != "${expected}" ]; then
        echo "ERROR: SHA256 mismatch for ${source_path}"
        echo "Expected: ${expected}"
        echo "Actual:   ${actual}"
        return 1
    fi

    echo "SHA256 OK: ${source_path}"
    return 0
}

# the signature file is just a checksum hash
signature_file_exists() {
    [ -n "$1" ] || return 1
    local source_path="$1"
    local sum_path="$(readlink -f "${source_path}").sum"
    if [ -f "${sum_path}" ]; then
        return 0
    else
        return 1
    fi
}

retry() {
    local max=$1
    shift
    local i=1
    while :; do
        if ! "$@"; then
            if [ "${i}" -ge "${max}" ]; then
                return 1
            fi
            i=$((i + 1))
            sleep 10
        else
            return 0
        fi
    done
}

invoke_download_command() {
    [ -n "$1" ]                   || return 1
    [ -n "$2" ]                   || return 1

    local temp_path="$1"
    local source_url="$2"
    case "${FILE_DOWNLOADER}" in
        use_wget)
            if ! wget -O "${temp_path}" \
                      --tries=1 --retry-connrefused --waitretry=5 \
                      "${source_url}"; then
                return 1
            fi
            ;;
        use_curl)
            if ! curl --fail --retry 1 --retry-connrefused --retry-delay 5 \
                      --output "$temp_path" \
                      --remote-time \
                      "$source_url"; then
                return 1
            fi
            ;;
        use_curl_socks5_proxy)
            if [ -z "${CURL_SOCKS5_PROXY}" ]; then
                echo "You must specify a SOCKS5 proxy for download command: ${FILE_DOWNLOADER}" >&2
                return 1
            fi
            if ! curl --socks5-hostname ${CURL_SOCKS5_PROXY} \
                      --fail --retry 1 --retry-connrefused --retry-delay 5 \
                      --output "$temp_path" \
                      --remote-time \
                      "$source_url"; then
                return 1
            fi
            ;;
        *)
            echo "Unsupported file download command: '${FILE_DOWNLOADER}'" >&2
            return 1
            ;;
    esac
    return 0
}

download_clean() {
    [ -n "$1" ]          || return 1
    [ -n "$2" ]          || return 1
    [ -n "$3" ]          || return 1

    local temp_path="$1"
    local source_url="$2"
    local target_path="$3"

    rm -f "${temp_path}"
    if ! invoke_download_command "${temp_path}" "${source_url}"; then
        rm -f "${temp_path}"
        if [ -f "${target_path}" ]; then
            return 0
        else
            return 1
        fi
    else
        if [ -f "${target_path}" ]; then
            rm -f "${temp_path}"
            return 0
        else
            if ! mv -f "${temp_path}" "${target_path}"; then
                rm -f "${temp_path}" "${target_path}"
                return 1
            fi
        fi
    fi

    return 0
}

download()
( # BEGIN sub-shell
    [ -n "$1" ]            || return 1
    [ -n "$2" ]            || return 1
    [ -n "$3" ]            || return 1
    [ -n "${CACHED_DIR}" ] || return 1

    local source_url="$1"
    local source="$2"
    local target_dir="$3"
    local cached_path="${CACHED_DIR}/${source}"
    local target_path="${target_dir}/${source}"
    local temp_path=""

    if [ ! -f "${cached_path}" ]; then
        mkdir -p "${CACHED_DIR}"
        if [ ! -f "${target_path}" ]; then
            cleanup() { rm -f "${cached_path}" "${temp_path}"; }
            trap 'cleanup; exit 130' INT
            trap 'cleanup; exit 143' TERM
            trap 'cleanup' EXIT
            temp_path=$(mktemp "${cached_path}.XXXXXX")
            if ! retry 1000 download_clean "${temp_path}" "${source_url}" "${cached_path}"; then
                return 1
            fi
            trap - EXIT INT TERM
        else
            cleanup() { rm -f "${cached_path}"; }
            trap 'cleanup; exit 130' INT
            trap 'cleanup; exit 143' TERM
            trap 'cleanup' EXIT
            if ! mv -f "${target_path}" "${cached_path}"; then
                return 1
            fi
            trap - EXIT INT TERM
        fi
    fi

    if [ ! -f "${target_path}" ]; then
        if [ -f "${cached_path}" ]; then
            ln -sfn "${cached_path}" "${target_path}"
        fi
    fi

    return 0
) # END sub-shell

clone_github()
( # BEGIN sub-shell
    [ -n "$1" ]            || return 1
    [ -n "$2" ]            || return 1
    [ -n "$3" ]            || return 1
    [ -n "$4" ]            || return 1
    [ -n "$5" ]            || return 1
    [ -n "${CACHED_DIR}" ] || return 1

    local source_url="$1"
    local source_version="$2"
    local source_subdir="$3"
    local source="$4"
    local target_dir="$5"
    local cached_path="${CACHED_DIR}/${source}"
    local target_path="${target_dir}/${source}"
    local temp_path=""
    local temp_dir=""
    local timestamp=""

    if [ ! -f "${cached_path}" ]; then
        umask 022
        mkdir -p "${CACHED_DIR}"
        if [ ! -f "${target_path}" ]; then
            cleanup() { rm -rf "${temp_path}" "${temp_dir}"; }
            trap 'cleanup; exit 130' INT
            trap 'cleanup; exit 143' TERM
            trap 'cleanup' EXIT
            temp_path=$(mktemp "${cached_path}.XXXXXX")
            temp_dir=$(mktemp -d "${target_dir}/temp.XXXXXX")
            mkdir -p "${temp_dir}"
            if ! retry 100 git clone "${source_url}" "${temp_dir}/${source_subdir}"; then
                return 1
            fi
            cd "${temp_dir}/${source_subdir}"
            if ! retry 100 git checkout ${source_version}; then
                return 1
            fi
            if ! retry 100 git submodule update --init --recursive; then
                return 1
            fi
            timestamp="$(git log -1 --format='@%ct')"
            rm -rf .git
            cd ../..
            #chmod -R g-w,o-w "${temp_dir}/${source_subdir}"
            if ! tar --numeric-owner --owner=0 --group=0 --sort=name --mtime="${timestamp}" \
                    -C "${temp_dir}" "${source_subdir}" \
                    -cv | xz -zc -7e -T0 >"${temp_path}"; then
                return 1
            fi
            touch -d "${timestamp}" "${temp_path}" || return 1
            mv -f "${temp_path}" "${cached_path}" || return 1
            rm -rf "${temp_dir}" || return 1
            trap - EXIT INT TERM
            sign_file "${cached_path}" "full_extract"
        else
            cleanup() { rm -f "${cached_path}"; }
            trap 'cleanup; exit 130' INT
            trap 'cleanup; exit 143' TERM
            trap 'cleanup' EXIT
            mv -f "${target_path}" "${cached_path}" || return 1
            trap - EXIT INT TERM
        fi
    fi

    if [ ! -f "${target_path}" ]; then
        if [ -f "${cached_path}" ]; then
            ln -sfn "${cached_path}" "${target_path}"
        fi
    fi

    return 0
) # END sub-shell

download_archive() {
    [ "$#" -eq 3 ] || [ "$#" -eq 5 ] || return 1

    local source_url="$1"
    local source="$2"
    local target_dir="$3"
    local source_version="$4"
    local source_subdir="$5"

    if [ -z "${source_version}" ]; then
        download "${source_url}" "${source}" "${target_dir}"
    else
        clone_github "${source_url}" "${source_version}" "${source_subdir}" "${source}" "${target_dir}"
    fi
}

apply_patch() {
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1

    local patch_file="$1"
    local target_dir="$2"

    if [ -f "${patch_file}" ]; then
        echo "Applying patch: ${patch_file}"
        if patch --dry-run --silent -p1 -d "${target_dir}/" -i "${patch_file}"; then
            if ! patch -p1 -d "${target_dir}/" -i "${patch_file}"; then
                echo "The patch failed."
                return 1
            fi
        else
            echo "The patch was not applied. Failed dry run."
            return 1
        fi
    else
        echo "Patch not found: ${patch_file}"
        return 1
    fi

    return 0
}

apply_patch_folder() {
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1

    local patch_dir="$1"
    local target_dir="$2"
    local patch_file=""
    local rc=0

    if [ -d "${patch_dir}" ]; then
        for patch_file in ${patch_dir}/*.patch; do
            if [ -f "${patch_file}" ]; then
                if ! apply_patch "${patch_file}" "${target_dir}"; then
                    rc=1
                fi
            fi
        done
    fi

    return ${rc}
}

apply_patches() {
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1

    local patch_file_or_dir="$1"
    local target_dir="$2"

    if [ -f "${patch_file_or_dir}" ]; then
        if ! apply_patch "${patch_file_or_dir}" "${target_dir}"; then
            return 1
        fi
    elif [ -d "${patch_file_or_dir}" ]; then
        if ! apply_patch_folder "${patch_file_or_dir}" "${target_dir}"; then
            return 1
        fi
    fi

    return 0
}

extract_package() {
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1

    local source_path="$1"
    local target_dir="$2"

    case "${source_path}" in
        *.tar.gz|*.tgz)
            tar xzvf "${source_path}" -C "${target_dir}" || return 1
            ;;
        *.tar.bz2|*.tbz)
            tar xjvf "${source_path}" -C "${target_dir}" || return 1
            ;;
        *.tar.xz|*.txz)
            tar xJvf "${source_path}" -C "${target_dir}" || return 1
            ;;
        *.tar.lz|*.tlz)
            tar xlvf "${source_path}" -C "${target_dir}" || return 1
            ;;
        *.tar.zst)
            tar xvf "${source_path}" -C "${target_dir}" || return 1
            ;;
        *.tar)
            tar xvf "${source_path}" -C "${target_dir}" || return 1
            ;;
        *)
            echo "Unsupported archive type: ${source_path}" >&2
            return 1
            ;;
    esac

    return 0
}

unpack_archive()
( # BEGIN sub-shell
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1

    local source_path="$1"
    local target_dir="$2"
    local dir_tmp=""

    if [ ! -d "${target_dir}" ]; then
        cleanup() { rm -rf "${dir_tmp}" "${target_dir}"; }
        trap 'cleanup; exit 130' INT
        trap 'cleanup; exit 143' TERM
        trap 'cleanup' EXIT
        dir_tmp=$(mktemp -d "${target_dir}.XXXXXX")
        mkdir -p "${dir_tmp}"
        if ! extract_package "${source_path}" "${dir_tmp}"; then
            return 1
        else
            # try to rename single sub-directory
            if ! mv -f "${dir_tmp}"/* "${target_dir}"/; then
                # otherwise, move multiple files and sub-directories
                mkdir -p "${target_dir}" || return 1
                mv -f "${dir_tmp}"/* "${target_dir}"/ || return 1
            fi
        fi
        rm -rf "${dir_tmp}" || return 1
        trap - EXIT INT TERM
    fi

    return 0
) # END sub-shell

unpack_archive_and_merge_into_target_directory()
( # BEGIN sub-shell
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1

    local source_path="$1"
    local target_dir="$2"
    local dir_tmp=""

    if [ -d "${target_dir}" ]; then
        cleanup() { rm -rf "${dir_tmp}"; }
        trap 'cleanup; exit 130' INT
        trap 'cleanup; exit 143' TERM
        trap 'cleanup' EXIT
        dir_tmp=$(mktemp -d "${target_dir}.XXXXXX")
        mkdir -p "${dir_tmp}"
        if ! extract_package "${source_path}" "${dir_tmp}"; then
            return 1
        else
            # merge directories
            local source_dir=$(printf '%s\n' "$dir_tmp"/*/ | head -n 1)

            find "$source_dir" -mindepth 1 -depth -exec sh -c '
                src="$1"
                dst="$2/${src#"$3"}"

                if [ -d "$src" ]; then
                    mkdir -p "$dst"
                    rmdir "$src"
                else
                    mkdir -p "$(dirname "$dst")"
                    mv -f "$src" "$dst"
                fi
            ' _ {} "$target_dir" "$source_dir" \;

        fi
        rm -rf "${dir_tmp}" || return 1
        trap - EXIT INT TERM
    fi

    return 0
) # END sub-shell

unpack_and_verify()
( # BEGIN sub-shell
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1

    local source_path="$1"
    local target_dir="$2"
    local expected="$3"
    local actual=""
    local sum_path="$(readlink -f "${source_path}").sum"
    local line=""
    local dir_tmp=""

    if [ ! -d "${target_dir}" ]; then
        cleanup() { rm -rf "${dir_tmp}" "${target_dir}"; }
        trap 'cleanup; exit 130' INT
        trap 'cleanup; exit 143' TERM
        trap 'cleanup' EXIT
        dir_tmp=$(mktemp -d "${target_dir}.XXXXXX")
        mkdir -p "${dir_tmp}"
        if ! extract_package "${source_path}" "${dir_tmp}"; then
            return 1
        else
            actual="$(hash_dir "${dir_tmp}")"

            if [ -z "${expected}" ]; then
                if [ ! -f "${sum_path}" ]; then
                    echo "ERROR: Signature file not found: ${sum_path}"
                    return 1
                else
                    IFS= read -r line <"${sum_path}" || return 1
                    expected=${line%%[[:space:]]*}
                    if [ -z "${expected}" ]; then
                        echo "ERROR: Bad signature file: ${sum_path}"
                        return 1
                    fi
                fi
            fi

            if [ "${actual}" != "${expected}" ]; then
                echo "ERROR: SHA256 mismatch for ${source_path}"
                echo "Expected: ${expected}"
                echo "Actual:   ${actual}"
                return 1
            fi

            echo "SHA256 OK: ${source_path}"

            # try to rename single sub-directory
            if ! mv -f "${dir_tmp}"/* "${target_dir}"/; then
                # otherwise, move multiple files and sub-directories
                mkdir -p "${target_dir}" || return 1
                mv -f "${dir_tmp}"/* "${target_dir}"/ || return 1
            fi
        fi
        rm -rf "${dir_tmp}" || return 1
        trap - EXIT INT TERM
    fi

    return 0
) # END sub-shell

get_latest_package() {
    [ "$#" -eq 3 ] || return 1

    local prefix=$1
    local middle=$2
    local suffix=$3
    local pattern=${prefix}${middle}${suffix}
    local latest=""
    local version=""

    (
        cd "$CACHED_DIR" || return 1

        set -- $pattern
        [ "$1" != "$pattern" ] || return 1   # no matches

        latest=$1
        for f do
            latest=$f
        done

        version=${latest#"$prefix"}
        version=${version%"$suffix"}
        printf '%s\n' "$version"
    )
    return 0
}

enable_options() {
    [ -n "$1" ] || return 1
    [ -n "$2" ] || return 1
    local p n
    $2 && p=enable || p=disable
    for n in $1; do printf -- "--%s-%s " "$p" "$n"; done
    return 0
}

contains() {
    case "$1" in
        *"$2"*) return 0 ;;
        *)      return 1 ;;
    esac
}

ends_with() {
    case "$1" in
        *"$2") return 0 ;;
        *)     return 1 ;;
    esac
}

system_name() {
    [ -n "$1" ] || return 1

    local config_guess="$1"
    [ -f "${config_guess}" ] || return 1

    export CC_FOR_BUILD="$(which gcc)"
    local system_name="$(${config_guess})"
    unset CC_FOR_BUILD
    echo "${system_name}"
    return 0
}

is_version_git() {
    case "$1" in
        *+git*)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

update_patch_library() {
    [ -n "$1" ]            || return 1
    [ -n "$2" ]            || return 1
    [ -n "$3" ]            || return 1
    [ -n "$4" ]            || return 1
    [ -n "${PARENT_DIR}" ] || return 1
    [ -n "${SCRIPT_DIR}" ] || return 1

    local git_commit="$1"
    local patches_dir="$2"
    local pkg_name="$3"
    local pkg_subdir="$4"
    local entware_packages_dir="${PARENT_DIR}/entware-packages"

    if [ ! -d "${entware_packages_dir}" ]; then
        cd "${PARENT_DIR}"
        git clone https://github.com/Entware/entware-packages
    fi

    cd "${entware_packages_dir}"
    git fetch origin
    git reset --hard "${git_commit}"
    [ -d "${patches_dir}" ] || return 1
    mkdir -p "${SCRIPT_DIR}/patches/${pkg_name}/${pkg_subdir}/entware"
    cp -pf "${patches_dir}"/* "${SCRIPT_DIR}/patches/${pkg_name}/${pkg_subdir}/entware/"
    cd ..

    return 0
}

check_static() {
    ldd() {
        if ${ARCH_NATIVE}; then
            "${PREFIX}/lib/libc.so" --list "$@"
        else
            true
        fi
    }

    local rc=0
    for bin in "$@"; do
        echo "Checking ${bin}"
        file "${bin}" || true
        if ${READELF} -d "${bin}" 2>/dev/null | grep NEEDED; then
            rc=1
        fi || true
        if [ -L "${bin}.static" ]; then
          rm "${bin}.static" 2>/dev/null || true
        fi 
        ldd "${bin}" 2>&1 || true
    done

    if [ ${rc} -eq 1 ]; then
        echo "*** NOT STATICALLY LINKED ***"
        echo "*** NOT STATICALLY LINKED ***"
        echo "*** NOT STATICALLY LINKED ***"
    fi

    return ${rc}
}

finalize_build()
( # BEGIN sub-shell
    set +x
    echo ""
    echo "Stripping symbols and sections from files..."
    ${STRIP} -v "$@"

    # Exit here, if the programs are not statically linked.
    # If any binaries are not static, check_static() returns 1
    # set -e will cause the shell to exit here, so renaming won't happen below.
    echo ""
    echo "Checking statically linked programs..."
    check_static "$@"

    # Append ".static" to the program names
    echo ""
    echo "Create symbolic link with .static suffix..."
    for bin in "$@"; do
        case "$bin" in
            *.static) : ;;   # do nothing
            *) ln -sfn "$(basename "${bin}")" "${bin}.static" ;;
        esac
    done

    return 0
) # END sub-shell

# temporarily hide shared libraries (.so) to force cmake to use the static ones (.a)
hide_shared_libraries() {
    if [ -d "${PREFIX}/lib_hidden" ]; then
        mv -f "${PREFIX}/lib_hidden/"* "${PREFIX}/lib/" || true
        rmdir "${PREFIX}/lib_hidden" || true
    fi
    mkdir -p "${PREFIX}/lib_hidden" || true
    mv -f "${PREFIX}/lib/"*".so"* "${PREFIX}/lib_hidden/" || true
    return 0
}

# restore the hidden shared libraries
restore_shared_libraries() {
    if [ -d "${PREFIX}/lib_hidden" ]; then
        mv -f "${PREFIX}/lib_hidden/"* "${PREFIX}/lib/" || true
        rmdir "${PREFIX}/lib_hidden" || true
    fi
    return 0
}

add_items_to_install_package()
( # BEGIN sub-shell
    [ -n "$1" ] || return 1
    [ -n "$PKG_ROOT" ]            || return 1
    [ -n "$PKG_ROOT_VERSION" ]    || return 1
    [ -n "$PACKAGER_ROOT" ]       || return 1
    [ -n "$PACKAGER_NAME" ]       || return 1
    [ -n "$CACHED_DIR" ]          || return 1

    local timestamp_file="$1"
    local pkg_files=""
    for fmt in gz xz; do
        local pkg_file="${PACKAGER_NAME}.tar.${fmt}"
        local pkg_path="${CACHED_DIR}/${pkg_file}"
        local temp_path=""
        local timestamp=""
        local compressor=""

        case "${fmt}" in
            gz) compressor="gzip -9 -n" ;;
            xz) compressor="xz -zc -7e -T0" ;;
        esac

        echo "[*] Add items to package (.${fmt})..."
        mkdir -p "${CACHED_DIR}"
        rm -f "${pkg_path}"
        rm -f "${pkg_path}.sum"
        cleanup() { rm -f "${temp_path}"; }
        trap 'cleanup; exit 130' INT
        trap 'cleanup; exit 143' TERM
        trap 'cleanup' EXIT
        temp_path=$(mktemp "${pkg_path}.XXXXXX")
        timestamp="@$(stat -c %Y "${timestamp_file}")"
        cd "${PACKAGER_ROOT}" || return 1
        if ! tar --numeric-owner --owner=0 --group=0 --sort=name --mtime="${timestamp}" \
                -C "${PACKAGER_ROOT}" * \
                -cv | ${compressor} >"${temp_path}"; then
            return 1
        fi
        touch -d "${timestamp}" "${temp_path}" || return 1
        chmod 644 "${temp_path}" || return 1
        mv -f "${temp_path}" "${pkg_path}" || return 1
        trap - EXIT INT TERM
        echo ""
        sign_file "${pkg_path}"

        if [ -z "${pkg_files}" ]; then
            pkg_files="${pkg_path}"
        else
            pkg_files="${pkg_files}\n${pkg_path}"
        fi
    done

    echo "[*] Finished creating the install package."
    echo ""
    echo "[*] Install package is here:"
    printf '%b\n' "${pkg_files}"
    echo ""

    return 0
) # END sub-shell

################################################################################
# Install the build environment
# ARM Linux musl Cross-Compiler v0.3.0
#
check_toolchain()
{
    if [ ! -d "${SYSROOT}" ]; then
        echo "Toolchain SYSROOT not found at ${SYSROOT}."
        echo
        return 1
    fi

    if [ ! -x "${CROSSBUILD_DIR}/bin/${TARGET}-gcc" ]; then
        echo "Missing ${TARGET}-gcc in ${CROSSBUILD_DIR}/bin"
        echo
        return 1
    fi

    if [ ! -x "${PREFIX}/lib/libc.so" ]; then
        echo "Missing libc.so in ${PREFIX}/lib"
        echo
        return 1
    fi

    return 0
}
install_build_environment() {
( #BEGIN sub-shell
PKG_NAME=cross-${TARGET}
get_latest() { get_latest_package "${PKG_NAME}-${HOST_CPU}-" "??????????????" ".tar.xz"; }
#PKG_VERSION="$(get_latest)" # this line will fail if you did not build a toolchain yourself
PKG_VERSION=0.3.0 # this line will cause a toolchain to be downloaded from Github
PKG_SOURCE="${PKG_NAME}-${HOST_CPU}-${PKG_VERSION}.tar.xz"
PKG_SOURCE_URL="https://github.com/solartracker/${PKG_NAME}/releases/download/${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_SOURCE_PATH="${CACHED_DIR}/${PKG_SOURCE}"

if signature_file_exists "${PKG_SOURCE_PATH}"; then
    # use an archived toolchain that you built yourself, along with a signature
    # file that was created automatically.  the version number is a 14 digit
    # timestamp and a symbolic link was automatically created for the release
    # asset that would normally have been downloaded. all this is done for you
    # by the toolchain build script: build-cross.sh
    #
    # Example of what your sources directory might look like:
    # cross-arm-linux-musleabi-armv7l-20260120150840.tar.xz
    # cross-arm-linux-musleabi-armv7l-20260120150840.tar.xz.sha256
    # cross-arm-linux-musleabi-armv7l-0.2.0.tar.xz -> cross-arm-linux-musleabi-armv7l-20260120150840.tar.xz
    # cross-arm-linux-musleabi-armv7l-0.2.0.tar.xz.sha256 -> cross-arm-linux-musleabi-armv7l-20260120150840.tar.xz.sha256
    #
    PKG_HASH=""
else
    # alternatively, the toolchain can be downloaded from Github. note that the version
    # number is the Github tag, instead of a 14 digit timestamp.
    case "${HOST_CPU}" in
        aarch64)
            case "${TARGET}" in
                arm-linux-musleabi)
                    # cross-arm-linux-musleabi-aarch64-0.3.0.tar.xz
                    PKG_HASH="e2c58b2b7bcf559da18e2c4803cf15b26d1e9a893fdf22a29c3584b5ae4c89eb"
                    ;;
                arm-linux-musleabihf)
                    # cross-arm-linux-musleabihf-aarch64-0.3.0.tar.xz
                    PKG_HASH="0698ff1a70f69c4ee6f2c088eb22e5f8b1f3adfff59a03b22730c3070fddfb65"
                    ;;
                aarch64-linux-musl)
                    # cross-aarch64-linux-musl-aarch64-0.3.0.tar.xz
                    PKG_HASH="b138aa2f0688058b44964b3c15ff3f1203d0a0ad639f84692b2fb3779faf3483"
                    ;;
            esac
            ;;
        armv7l)
            case "${TARGET}" in
                arm-linux-musleabi)
                    # cross-arm-linux-musleabi-armv7l-0.3.0.tar.xz
                    PKG_HASH="04c9921292c1578a57bb2b3c375919d42f906acc98ae7b0de75837b25dad5cc7"
                    ;;
                arm-linux-musleabihf)
                    # cross-arm-linux-musleabihf-armv7l-0.3.0.tar.xz
                    PKG_HASH="3379c3255e49444f9ba9e5bc39b3d479f3395ca0a5ce8a81d6d8df67b788fa99"
                    ;;
                aarch64-linux-musl)
                    # cross-aarch64-linux-musl-armv7l-0.3.0.tar.xz
                    PKG_HASH="7a018376a99728bfa1c621fe4d56a43b45018ae839cb380976b6f46fb88cf955"
                    ;;
            esac
            ;;
        x86_64)
            case "${TARGET}" in
                arm-linux-musleabi)
                    # cross-arm-linux-musleabi-x86_64-0.3.0.tar.xz
                    PKG_HASH="ff2751385e947ae9a08d0b21a9513fd69a49f49851133b1083a557efcd3eeb74"
                    ;;
                arm-linux-musleabihf)
                    # cross-arm-linux-musleabihf-x86_64-0.3.0.tar.xz
                    PKG_HASH="06af531aadc092d9d9da921b02d85e0e11a16ea07745e6337f629b28e3b5d061"
                    ;;
                aarch64-linux-musl)
                    # cross-aarch64-linux-musl-x86_64-0.3.0.tar.xz
                    PKG_HASH="48da852c552bfd98fab79ec1a4a8ef67f4bf68d3e7c45039627a179d34d5f4a1"
                    ;;
            esac
            ;;
        *)
            echo "Unsupported CPU architecture: "${HOST_CPU} >&2
            exit 1
            ;;
    esac
fi

# Check if toolchain sysroot exists and install the toolchain, if needed
if ! check_toolchain; then
    echo "Toolchain components are missing. Installing toolchain..."
    echo ""
    cd ${PARENT_DIR}
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "${CACHED_DIR}"
    verify_hash "${PKG_SOURCE_PATH}" "${PKG_HASH}"
    if [ ! -d "${CROSSBUILD_DIR}" ]; then
        unpack_archive "${PKG_SOURCE_PATH}" "${CROSSBUILD_DIR}"
    else
        unpack_archive_and_merge_into_target_directory "${PKG_SOURCE_PATH}" "${CROSSBUILD_DIR}"
    fi
fi

# Check toolchain again
if ! check_toolchain; then
    echo "ERROR: Toolchain installation appears incomplete."
    exit 1
fi

) #END sub-shell
} #END install_build_environment()


################################################################################
download_and_compile() {
( #BEGIN sub-shell
export PATH="${CROSSBUILD_DIR}/bin:${PATH}"
mkdir -p "${SRC_ROOT}"
#mkdir -p "${STAGE_DIR}"
create_cmake_toolchain_file

#if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
################################################################################
# libdeflate-1.25
(
PKG_NAME=libdeflate
PKG_VERSION=1.25
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://github.com/ebiggers/libdeflate/releases/download/v${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="fed5cd22f00f30cc4c2e5329f94e2b8a901df9fa45ee255cb70e2b0b42344477"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    rm -rf build
    mkdir -p build
    cd build

    cmake .. \
        -DCMAKE_TOOLCHAIN_FILE=${SRC_ROOT}/arm-musl.toolchain.cmake \
        -DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE} \
        -DCMAKE_VERBOSE_MAKEFILE=${CMAKE_VERBOSE_MAKEFILE} \
        -DCMAKE_PREFIX_PATH="${PREFIX}" \
        -DCMAKE_INSTALL_PREFIX="${PREFIX}" \
        -DCMAKE_EXE_LINKER_FLAGS="-static -static-libgcc -static-libstdc++"

    $MAKE
    make install

    cd ..

    touch __package_installed
fi
)
#fi # if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"

################################################################################
# zlib-1.3.1
(
PKG_NAME=zlib
PKG_VERSION=1.3.1
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.xz"
PKG_SOURCE_URL="https://github.com/madler/zlib/releases/download/v${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="38ef96b8dfe510d42707d9c781877914792541133e1870841463bfa73f883e32"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    ./configure \
        --prefix="${PREFIX}" \
        --static \
    || handle_configure_error $?

    $MAKE
    make install

    touch __package_installed
fi
)

################################################################################
# bzip2-1.0.8
(
PKG_NAME=bzip2
PKG_VERSION=1.0.8
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://sourceware.org/pub/${PKG_NAME}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    export CFLAGS="${CFLAGS} -static"

    make distclean || true

    $MAKE \
        CC="$CC" \
        AR="$AR" \
        RANLIB="$RANLIB" \
        CFLAGS="$CFLAGS" \
        bzip2 bzip2recover libbz2.a

    make install PREFIX="${PREFIX}"

    finalize_build \
        "${PREFIX}/bin/bzip2" \
        "${PREFIX}/bin/bunzip2" \
        "${PREFIX}/bin/bzcat" \
        "${PREFIX}/bin/bzip2recover"

    touch __package_installed
fi
)

################################################################################
# lz4-1.10.0
(
PKG_NAME=lz4
PKG_VERSION=1.10.0
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://github.com/lz4/lz4/releases/download/v${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="537512904744b35e232912055ccf8ec66d768639ff3abe5788d90d792ec5f48b"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    make clean || true
    $MAKE lib
    make install PREFIX=${PREFIX}

    touch __package_installed
fi
)

################################################################################
# xz-5.8.2
(
PKG_NAME=xz
PKG_VERSION=5.8.2
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.xz"
PKG_SOURCE_URL="https://github.com/tukaani-project/xz/releases/download/v${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="890966ec3f5d5cc151077879e157c0593500a522f413ac50ba26d22a9a145214"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-year2038 \
        --enable-static \
        --disable-shared \
        --disable-assembler \
        --disable-dependency-tracking \
        --disable-nls \
        --disable-rpath \
        --disable-scripts \
    || handle_configure_error $?

    $MAKE
    make install

    touch __package_installed
fi
)

################################################################################
# zstd-1.5.7
(
PKG_NAME=zstd
PKG_VERSION=1.5.7
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://github.com/facebook/zstd/releases/download/v${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="eb33e51f49a15e023950cd7825ca74a4a2b43db8354825ac24fc1b7ee09e6fa3"

#PKG_NAME=zstd
#PKG_VERSION="1.5.7+git"
#PKG_SOURCE_URL="https://github.com/facebook/zstd.git"
#PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
#PKG_SOURCE_VERSION="f8745da6ff1ad1e7bab384bd1f9d742439278e99"
#PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}-${PKG_SOURCE_VERSION}.tar.xz"
#PKG_HASH_VERIFY="full_extract"
#PKG_HASH="ae83002690aba91a210f3efc2dbf00aee5266f9b68f47b1130c95dd6a1a48e4b"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "." "${PKG_SOURCE_VERSION}" "${PKG_SOURCE_SUBDIR}"
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}" "${PKG_HASH_VERIFY}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    $MAKE zstd \
        LDFLAGS="-static ${LDFLAGS}" \
        CFLAGS="${CFLAGS}" \
        LIBS="${PREFIX}/lib/libz.a ${PREFIX}/lib/liblzma.a ${PREFIX}/lib/liblz4.a"

    make install

    # strip and verify there are no dependencies for static build
    finalize_build "${PREFIX}/bin/zstd"

    touch __package_installed
fi
)

################################################################################
# libiconv-1.18
(
PKG_NAME=libiconv
PKG_VERSION=1.18
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://ftp.gnu.org/gnu/${PKG_NAME}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="3b08f5f4f9b4eb82f151a7040bfd6fe6c6fb922efe4b1659c66ea933276965e8"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-static \
        --disable-shared \
        --disable-rpath \
        --disable-nls \
        --disable-dependency-tracking \
        --disable-silent-rules \
        --enable-year2038 \
    || handle_configure_error $?

    $MAKE
    make install

    touch __package_installed
fi
)

################################################################################
# libunistring-1.4.1
(
PKG_NAME=libunistring
PKG_VERSION=1.4.1
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://ftp.gnu.org/gnu/${PKG_NAME}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="12542ad7619470efd95a623174dcd4b364f2483caf708c6bee837cb53a54cb9d"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-static \
        --disable-shared \
        --disable-rpath \
        --disable-dependency-tracking \
        --disable-silent-rules \
        --enable-year2038 \
    || handle_configure_error $?

    $MAKE
    make install

    touch __package_installed
fi
)

################################################################################
# gettext-0.26
(
PKG_NAME=gettext
PKG_VERSION=0.26
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://ftp.gnu.org/gnu/${PKG_NAME}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="39acf4b0371e9b110b60005562aace5b3631fed9b1bb9ecccfc7f56e58bb1d7f"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-static \
        --disable-shared \
        --disable-rpath \
        --disable-nls \
        --disable-tools \
        --disable-csharp \
        --disable-java \
        --disable-modula2 \
        --disable-d \
        --disable-libasprintf \
        --disable-openmp \
        --disable-curses \
        --without-gettext \
        --disable-dependency-tracking \
        --disable-silent-rules \
        --enable-year2038 \
    || handle_configure_error $?

    $MAKE
    make install

    touch __package_installed
fi
)

################################################################################
# libidn2-2.3.8
(
PKG_NAME=libidn2
PKG_VERSION=2.3.8
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://ftp.gnu.org/gnu/libidn/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="f557911bf6171621e1f72ff35f5b1825bb35b52ed45325dcdee931e5d3c0787a"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-static \
        --disable-shared \
        --disable-rpath \
        --disable-nls \
        --disable-dependency-tracking \
        --disable-silent-rules \
        --enable-year2038 \
    || handle_configure_error $?

    $MAKE
    make install

    touch __package_installed
fi
)

#if contains "${BUILD_TRANSMISSION_VERSION}" "3.00" || contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
################################################################################
# libnatpmp-20230423
(
PKG_NAME=libnatpmp
PKG_VERSION=20230423
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://miniupnp.tuxfamily.org/files/download.php?file=${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="0684ed2c8406437e7519a1bd20ea83780db871b3a3a5d752311ba3e889dbfc70"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    apply_patches "${SCRIPT_DIR}/patches/${PKG_NAME}/libnatpmp-20230423/solartracker" "."

    $MAKE CC=${CC} CFLAGS="${CFLAGS} -DENABLE_STRNATPMPERR"
    make install INSTALLPREFIX=${PREFIX}

    finalize_build "${PREFIX}/bin/natpmpc"

    touch __package_installed
fi
)
#fi # if contains "${BUILD_TRANSMISSION_VERSION}" "3.00" || contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"

#if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
################################################################################
# miniupnpc-2.2.8
(
PKG_NAME=miniupnpc
PKG_VERSION=2.2.8
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://miniupnp.tuxfamily.org/files/download.php?file=${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="05b929679091b9921b6b6c1f25e39e4c8d1f4d46c8feb55a412aa697aee03a93"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    apply_patches "${SCRIPT_DIR}/patches/${PKG_NAME}/miniupnpc-2.2.8/entware" "."

    $MAKE CC=${CC} CFLAGS="${CFLAGS}"
    make install INSTALLPREFIX=${PREFIX}

    touch __package_installed

fi
)
#fi # if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"

if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
################################################################################
# libpsl-0.21.5
(
PKG_NAME=libpsl
PKG_VERSION=0.21.5
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://github.com/rockdaboot/libpsl/releases/download/${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="1dcc9ceae8b128f3c0b3f654decd0e1e891afc6ff81098f227ef260449dae208"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-static \
        --disable-shared \
        --disable-nls \
        --disable-rpath \
        --disable-dependency-tracking \
        --disable-runtime \
        --without-libiconv-prefix \
        --without-libintl-prefix \
    || handle_configure_error $?

    $MAKE
    make install

    touch __package_installed
fi
)
fi # if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"

if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
################################################################################
# libutp-20230214+git
(
PKG_NAME=libutp
PKG_SOURCE_DATE="20230214"
PKG_VERSION="${PKG_SOURCE_DATE}+git"
PKG_SOURCE_VERSION="c95738b1a6644b919e5b64d3ea9736cfc5894e0b"
PKG_SOURCE_URL="https://github.com/transmission/libutp/archive/${PKG_SOURCE_VERSION}.tar.gz"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}-${PKG_SOURCE_VERSION}.tar.gz"
PKG_HASH="d856fde68828d52eb39df40e15ad5dc4efaa9a51d4121bcbfbe47fed2163d20a"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    rm -rf build
    mkdir -p build
    cd build

    cmake .. \
        -DCMAKE_TOOLCHAIN_FILE=${SRC_ROOT}/arm-musl.toolchain.cmake \
        -DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE} \
        -DCMAKE_VERBOSE_MAKEFILE=${CMAKE_VERBOSE_MAKEFILE} \
        -DCMAKE_PREFIX_PATH="${PREFIX}" \
        -DCMAKE_INSTALL_PREFIX="${PREFIX}" \
        -DLIBUTP_SHARED=NO \
        -DLIBUTP_ENABLE_INSTALL=YES \
        -DLIBUTP_ENABLE_WERROR=OFF \
        -DLIBUTP_BUILD_PROGRAMS=NO \
        -DCMAKE_POSITION_INDEPENDENT_CODE=ON

    $MAKE
    make install

    cd ..

    touch __package_installed
fi
)
fi # if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"

if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
################################################################################
# libb64-20200908+git
(
PKG_NAME=libb64
PKG_SOURCE_DATE="20200908"
PKG_VERSION="${PKG_SOURCE_DATE}+git"
PKG_SOURCE_VERSION="b5edeafc89853c48fa41a4c16393a1fdc8638ab6"
PKG_SOURCE_URL="https://github.com/libb64/libb64/archive/${PKG_SOURCE_VERSION}.tar.gz"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}-${PKG_SOURCE_VERSION}.tar.gz"
PKG_HASH="dcdd5923d61e7f9d0deab773490a3613afd94abc2ca15ccebdf59a848650182c"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    apply_patches "${SCRIPT_DIR}/patches/${PKG_NAME}/libb64-20200908+git/entware" "."

    mkdir -p ${PREFIX}/include/b64
    cp -p include/b64/*.h ${PREFIX}/include/b64/

    $MAKE all_src CC=${CC} CFLAGS="${CFLAGS}"

    mkdir -p ${PREFIX}/lib/
    cp -p src/*.a ${PREFIX}/lib/

    touch __package_installed
fi
)
fi # if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"

if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
################################################################################
# dht-0.28
(
exit 0 # not used because DHT is bundled with Transmission
PKG_NAME=dht
PKG_VERSION=0.28
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://github.com/jech/dht/archive/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="2f91db29636ca84503b4bb59d7a4a6a681c3a547e12ef775f83e99b69be92f2d"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    # build library
    export LIBS="-lcrypt"
    ${CC} -c dht.c dht.o
    ${AR} rcs libdht.a dht.o
    ${RANLIB} libdht.a

    # install
    mkdir -p ${PREFIX}/include
    mkdir -p ${PREFIX}/lib
    cp -p dht.h ${PREFIX}/include/
    cp -p libdht.a ${PREFIX}/lib/

    touch __package_installed
fi
)
fi # if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"

################################################################################
# openssl-3.6.0
(
PKG_NAME=openssl
PKG_VERSION=3.6.0
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.gz"
PKG_SOURCE_URL="https://github.com/openssl/openssl/releases/download/openssl-${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="b6a5f44b7eb69e3fa35dbf15524405b44837a481d43d81daddde3ff21fcbb8e9"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    export LDFLAGS="-static ${LDFLAGS}"
    export LIBS="-lzstd -lz"
    export CFLAGS="${CFLAGS} -Wno-int-conversion"

    ./Configure linux-armv4 no-asm \
        enable-zlib enable-zstd no-shared \
        no-tests no-fuzz-afl no-fuzz-libfuzzer no-gost no-err no-unit-test \
        no-err no-async \
        no-aria no-sm2 no-sm3 no-sm4 \
        no-dso no-ssl3 no-comp \
        enable-rc5 \
        --prefix="${PREFIX}" \
        --with-rand-seed=devrandom \
        -DOPENSSL_PREFER_CHACHA_OVER_GCM

    $MAKE
    make install

    # strip and verify there are no dependencies for static build
    finalize_build "${PREFIX}/bin/openssl"

    touch __package_installed
fi
)

################################################################################
# curl-8.17.0
(
PKG_NAME=curl
PKG_VERSION=8.17.0
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.xz"
PKG_SOURCE_URL="https://github.com/curl/curl/releases/download/curl-$(echo "${PKG_VERSION}" | tr '.' '_')/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="955f6e729ad6b3566260e8fef68620e76ba3c31acf0a18524416a185acf77992"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    export LIBS="-lidn2 -lssl -lcrypto -lzstd -lz"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-static \
        --disable-shared \
        --disable-debug \
        --disable-curldebug \
        --enable-http \
        --disable-gopher \
        --disable-dict \
        --disable-telnet \
        --disable-manual \
        --disable-libcurl-option \
        --disable-threaded-resolver \
        --with-ca-bundle="/etc/ssl/certs/ca-certificates.crt" \
        --disable-dependency-tracking \
        --enable-optimize \
        --disable-silent-rules \
        --disable-rt \
        --without-libpsl \
        --with-openssl \
        --with-zlib \
        --with-zstd \
    || handle_configure_error $?

    $MAKE LDFLAGS="-static -all-static ${LDFLAGS}"
    make install

    # strip and verify there are no dependencies for static build
    finalize_build "${PREFIX}/bin/curl"

    touch __package_installed
fi
)

################################################################################
# libevent-2.1.12
(
PKG_NAME=libevent
PKG_VERSION=2.1.12
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}-stable.tar.gz"
PKG_SOURCE_URL="https://github.com/libevent/libevent/releases/download/release-${PKG_VERSION}-stable/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="92e6de1be9ec176428fd2367677e61ceffc2ee1cb119035037a27d346b0403bb"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    export LIBS="-lssl -lcrypto"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-static \
        --disable-shared \
        --disable-debug-mode \
        --disable-libevent-regress \
        --disable-samples \
        --enable-function-sections \
        --disable-dependency-tracking \
        --disable-doxygen-doc \
    || handle_configure_error $?

    $MAKE
    make install

    touch __package_installed
fi
)

if contains "${BUILD_TRANSMISSION_VERSION}" "3.00"; then
################################################################################
# transmission-3.00
(
PKG_NAME=transmission
PKG_VERSION=3.00
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.xz"
PKG_SOURCE_URL="https://github.com/transmission/transmission/releases/download/${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="9144652fe742f7f7dd6657716e378da60b751aaeda8bef8344b3eefc4db255f2"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    apply_patches "${SCRIPT_DIR}/patches/${PKG_NAME}/transmission-3.00/entware" "."

    # uninstall other version of Transmission that may already be installed
    rm -rf "${PREFIX}/bin/transmission-cli" \
           "${PREFIX}/bin/transmission-create" \
           "${PREFIX}/bin/transmission-daemon" \
           "${PREFIX}/bin/transmission-edit" \
           "${PREFIX}/bin/transmission-remote" \
           "${PREFIX}/bin/transmission-show" \
           "${PREFIX}/share/transmission"

    # temporarily hide shared libraries (.so) to force cmake to use static ones (.a)
    hide_shared_libraries

    export LDFLAGS="-static ${LDFLAGS}" # use static linking for tests run by configure
    export LIBS="-lcurl -lssl -lcrypto -levent -lzstd -lz -lm -lpthread -lrt"

    ./configure \
        --prefix="${PREFIX}" \
        --host="${HOST}" \
        --enable-static \
        --disable-shared \
        --disable-nls \
        --disable-silent-rules \
        --disable-dependency-tracking \
        --enable-daemon \
        --enable-cli \
        --without-gtk \
        --enable-largefile \
        --enable-lightweight \
        --with-crypto=openssl \
    || handle_configure_error $?

    export LDFLAGS="-all-static ${LDFLAGS}" # make static executable

    $MAKE V=1
    make install DESTDIR="" PREFIX="${PREFIX}"

    # restore the hidden shared libraries
    restore_shared_libraries

    # strip and verify there are no dependencies for static build
    finalize_build \
        "${PREFIX}/bin/transmission-cli" \
        "${PREFIX}/bin/transmission-create" \
        "${PREFIX}/bin/transmission-daemon" \
        "${PREFIX}/bin/transmission-edit" \
        "${PREFIX}/bin/transmission-remote" \
        "${PREFIX}/bin/transmission-show"

    touch __package_installed
fi
)
fi # if contains "${BUILD_TRANSMISSION_VERSION}" "3.00"

if contains "${BUILD_TRANSMISSION_VERSION}" "4.1.4"; then
generate_patches_for_static_linking() {
    # generate patches
    mkdir -p "${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/system"
    mkdir -p "${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/bundled"
    diff -u "./cli/CMakeLists.txt" "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/cli/system/CMakeLists.txt" >"${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/system/101-static-cli-system.patch" || true
    diff -u "./cli/CMakeLists.txt" "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/cli/bundled/CMakeLists.txt" >"${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/bundled/102-static-cli-bundled.patch" || true
    diff -u "./daemon/CMakeLists.txt" "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/daemon/system/CMakeLists.txt" >"${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/system/103-static-daemon-system.patch" || true
    diff -u "./daemon/CMakeLists.txt" "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/daemon/bundled/CMakeLists.txt" >"${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/bundled/104-static-daemon-bundled.patch" || true
    diff -u "./utils/CMakeLists.txt" "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/utils/system/CMakeLists.txt" >"${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/system/105-static-utils-system.patch" || true
    diff -u "./utils/CMakeLists.txt" "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/utils/bundled/CMakeLists.txt" >"${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/bundled/106-static-utils-bundled.patch" || true

    # change the shared library names (.so) to static ones (.a) with proper link order
    if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
        cp -p "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/daemon/system/CMakeLists.txt" "./daemon/"
        cp -p "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/cli/system/CMakeLists.txt" "./cli/"
        cp -p "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/utils/system/CMakeLists.txt" "./utils/"
    else
        cp -p "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/daemon/bundled/CMakeLists.txt" "./daemon/"
        cp -p "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/cli/bundled/CMakeLists.txt" "./cli/"
        cp -p "${SCRIPT_DIR}/files/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/utils/bundled/CMakeLists.txt" "./utils/"
    fi
    return 0
}
fi # if contains "${BUILD_TRANSMISSION_VERSION}" "4.1.4"

if contains "${BUILD_TRANSMISSION_VERSION}" "4.1.4"; then
################################################################################
# transmission-4.1.4
(
PKG_NAME=transmission
PKG_VERSION=4.1.4
PKG_SOURCE="${PKG_NAME}-${PKG_VERSION}.tar.xz"
PKG_SOURCE_URL="https://github.com/transmission/transmission/releases/download/${PKG_VERSION}/${PKG_SOURCE}"
PKG_SOURCE_SUBDIR="${PKG_NAME}-${PKG_VERSION}"
PKG_HASH="86e7aa020cdf64826447034bc85f4d3b7c848d8c0891d9dc9b9fddfb2c805d22"

mkdir -p "${SRC_ROOT}/${PKG_NAME}"
cd "${SRC_ROOT}/${PKG_NAME}"

if [ ! -f "${PKG_SOURCE_SUBDIR}/__package_installed" ]; then
    rm -rf "${PKG_SOURCE_SUBDIR}"
    download_archive "${PKG_SOURCE_URL}" "${PKG_SOURCE}" "."
    verify_hash "${PKG_SOURCE}" "${PKG_HASH}"
    unpack_archive "${PKG_SOURCE}" "${PKG_SOURCE_SUBDIR}"
    cd "${PKG_SOURCE_SUBDIR}"

    # apply patches
    apply_patches "${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker" "."

    # change the shared library names (.so) to static ones (.a) with proper link order
    if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
        apply_patches "${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/system" "."
    else
        apply_patches "${SCRIPT_DIR}/patches/${PKG_NAME}/${PKG_SOURCE_SUBDIR}/solartracker/bundled" "."
    fi
    #generate_patches_for_static_linking

    # temporarily hide shared libraries (.so) to force cmake to use static ones (.a)
    hide_shared_libraries

    # miniupnpc directory is empty, but we can link to the actual location
#    [ ! -d third-party/miniupnpc ] || rmdir third-party/miniupnpc
#    ln -sfn miniupnp/miniupnpc third-party/miniupnpc

    # uninstall other version of Transmission that may already be installed
    rm -rf "${PREFIX}/bin/transmission-cli" \
           "${PREFIX}/bin/transmission-create" \
           "${PREFIX}/bin/transmission-daemon" \
           "${PREFIX}/bin/transmission-edit" \
           "${PREFIX}/bin/transmission-remote" \
           "${PREFIX}/bin/transmission-show" \
           "${PREFIX}/share/transmission"

    rm -rf build
    mkdir -p build
    cd build

#    if contains "${BUILD_TRANSMISSION_VERSION}" "system_third_party"; then
#        mkdir -p include/dht
#        mkdir -p lib/third-party/dht
#        cp -p ${PREFIX}/include/dht.h include/dht/
#        cp -p ${PREFIX}/lib/libdht.a lib/third-party/dht/
#    fi

    cmake .. \
        -DCMAKE_TOOLCHAIN_FILE=${SRC_ROOT}/arm-musl.toolchain.cmake \
        -DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE} \
        -DCMAKE_VERBOSE_MAKEFILE=${CMAKE_VERBOSE_MAKEFILE} \
        -DCMAKE_PREFIX_PATH="${PREFIX}" \
        -DCMAKE_INSTALL_PREFIX="${PREFIX}" \
        -DHAVE_LIBQUOTA:BOOL=NO \
        -DHAVE_SENDFILE64:BOOL=NO \
        -DHAVE_FALLOCATE64:BOOL=NO \
        -DHAVE_HTONLL:BOOL=NO \
        -DHAVE_NTOHLL:BOOL=NO \
        -DENABLE_CLI:BOOL=YES \
        -DENABLE_GTK:BOOL=NO \
        -DENABLE_QT:BOOL=NO \
        -DENABLE_MAC:BOOL=NO \
        -DENABLE_TESTS:BOOL=NO \
        -DENABLE_NLS:BOOL=NO \
        -DENABLE_UTP:BOOL=YES \
        -DRUN_CLANG_TIDY:BOOL=NO \
        -DWITH_INOTIFY:BOOL=YES \
        -DWITH_KQUEUE:BOOL=NO \
        -DWITH_SYSTEMD:BOOL=NO \
        -DBUILD_SHARED_LIBS=OFF \
        -DUSE_SYSTEM_DEFLATE:BOOL=YES \
        -DUSE_SYSTEM_MINIUPNPC:BOOL=YES \
        -DUSE_SYSTEM_NATPMP:BOOL=YES \
        -DCMAKE_FIND_LIBRARY_SUFFIXES=".a" \
        -DCMAKE_EXE_LINKER_FLAGS="-static -static-libstdc++ -static-libgcc"

    $MAKE
    make install

    cd ..

    # restore the hidden shared libraries
    restore_shared_libraries

    # strip and verify there are no dependencies for static build
    finalize_build \
        "${PREFIX}/bin/transmission-cli" \
        "${PREFIX}/bin/transmission-create" \
        "${PREFIX}/bin/transmission-daemon" \
        "${PREFIX}/bin/transmission-edit" \
        "${PREFIX}/bin/transmission-remote" \
        "${PREFIX}/bin/transmission-show"

    touch __package_installed
fi
)
fi # if contains "${BUILD_TRANSMISSION_VERSION}" "4.1.4"

) #END sub-shell
set +x
echo ""
echo "[*] Finished compiling ${PKG_ROOT} ${BUILD_TRANSMISSION_VERSION}"
echo ""

return 0
} #END download_and_compile()

################################################################################
# Initialize
#
#export TARGET=arm-linux-musleabi     # 32-bit ARMv7 soft-float + musl libc
#export TARGET=arm-linux-musleabihf   # 32-bit ARMv7 hard-float + musl libc
#export TARGET=aarch64-linux-musl     # 64-bit ARMv8 + musl libc
[ -n "${TARGET}" ] || exit 1

PATH_CMD="$(readlink -f -- "$0")"
SCRIPT_DIR="$(dirname -- "$(readlink -f -- "$0")")"
PARENT_DIR="$(dirname -- "$(dirname -- "$(readlink -f -- "$0")")")"
CACHED_DIR="${PARENT_DIR}/solartracker-sources"
FILE_DOWNLOADER='use_wget'
#FILE_DOWNLOADER='use_curl'
#FILE_DOWNLOADER='use_curl_socks5_proxy'; CURL_SOCKS5_PROXY="192.168.1.1:9150"
set -e
set -x
# Workaround for autotools system name detection when cross-compiling
SYSTEM="$(system_name "${SCRIPT_DIR}/files/config.guess")"

CROSSBUILD_SUBDIR="solartracker-cross-build"
CROSSBUILD_DIR="${PARENT_DIR}/${CROSSBUILD_SUBDIR}"
TARGET_DIR="${CROSSBUILD_DIR}/${TARGET}"

HOST_CPU="$(uname -m)"
SYSROOT="${TARGET_DIR}/sysroot"
export PREFIX="${SYSROOT}"
export HOST=${TARGET}

CROSS_PREFIX=${TARGET}-
export CC=${CROSS_PREFIX}gcc
export CXX=${CROSS_PREFIX}g++
export AR=${CROSS_PREFIX}ar
export LD=${CROSS_PREFIX}ld
export RANLIB=${CROSS_PREFIX}ranlib
export OBJCOPY=${CROSS_PREFIX}objcopy
export STRIP=${CROSS_PREFIX}strip
export READELF=${CROSS_PREFIX}readelf

case "${TARGET}" in
    arm-linux-musleabi)
        GCC_CXX_FLAGS="-march=armv7-a -mtune=cortex-a9 -marm -mfloat-abi=soft -mabi=aapcs-linux"
        PKG_TARGET_CPU=armv7
        ;;
    arm-linux-musleabihf)
        GCC_CXX_FLAGS="-march=armv7-a -mtune=cortex-a9 -marm -mfpu=vfpv3-d16 -mfloat-abi=hard -mabi=aapcs-linux"
        PKG_TARGET_CPU=armv7hf
        ;;
    aarch64-linux-musl)
        GCC_CXX_FLAGS="-march=armv8-a -mtune=generic -mabi=lp64"
        PKG_TARGET_CPU=aarch64
        ;;
    '')
        printf '\nMissing target system: "%s"\n\n' "${TARGET}"
        return 1
        ;;
    *)
        printf '\nUnrecognized target system: "%s"\n\n' "${TARGET}"
        return 1
        ;;
esac

case "${HOST_CPU}" in
    armv7l)
        case "${TARGET}" in
            arm-linux-musleabi|arm-linux-musleabihf)
                NATIVE_TARGET=true
                ;;
            *)
                NATIVE_TARGET=false
                ;;
        esac
        ;;
    aarch64)
        case "${TARGET}" in
            aarch64-linux-musl)
                NATIVE_TARGET=true
                ;;
            *)
                NATIVE_TARGET=false
                ;;
        esac
        ;;
    *)
        NATIVE_TARGET=false
        ;;
esac

CFLAGS_COMMON="-O3 ${GCC_CXX_FLAGS} -fomit-frame-pointer -ffunction-sections -fdata-sections -pipe -Wall -fPIC"

#CFLAGS_COMMON="-g3 -ggdb3 -O0 -fno-omit-frame-pointer -fno-inline -march=armv7-a -mtune=cortex-a9 -marm -mfloat-abi=soft -mabi=aapcs-linux -ffunction-sections -fdata-sections -pipe -Wall -fPIC"

export CFLAGS="${CFLAGS_COMMON} -std=gnu11"
export CXXFLAGS="${CFLAGS_COMMON} -std=gnu++17"
export LDFLAGS="-L${PREFIX}/lib -Wl,--gc-sections"
export CPPFLAGS="-I${PREFIX}/include -D_GNU_SOURCE"

MAKE="make -j$(grep -c ^processor /proc/cpuinfo)" # parallelism
#MAKE="make -j1"                                  # one job at a time

export PKG_CONFIG="pkg-config"
export PKG_CONFIG_LIBDIR="${PREFIX}/lib/pkgconfig"
unset PKG_CONFIG_PATH

################################################################################
# Enter main
#
main
echo ""
echo "[*] Script exited cleanly."
echo ""

