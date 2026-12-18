#!/usr/bin/env bash
set -euo pipefail

root=$PWD
cd "$1"
package=libheif_binary
mkdir -p "$package"/{bin,lib,licenses}

fetch() {
    local name=$1 url sha
    source "$root/versions/$name.env"
    url=${name^^}_URL
    sha=${name^^}_SHA256
    curl -fsSL "${!url}" -o "$name.tar.gz"
    echo "${!sha}  $name.tar.gz" | sha256sum -c -
    mkdir "$name"
    tar -xzf "$name.tar.gz" -C "$name" --strip-components=1
}

case "$MSYSTEM" in
    CLANG64) machine=i386:x86-64 ;;
    CLANGARM64) machine=arm64 ;;
    *) echo "Unsupported MSYS2 environment: $MSYSTEM" >&2; exit 1 ;;
esac

prefix="$root/windows/build/$MSYSTEM"
key=$(make -s --no-print-directory -C "$root/windows" codec-key)
if [[ ! -f "$prefix/.done" || $(cat "$prefix/.done") != "$key" ]]; then
    rm -rf "$prefix"
    source "$root/windows/codecs.sh"
    echo "$key" > "$prefix/.done"
fi
cp "$prefix"/licenses/{x265,libde265,aom,libpng,libjpeg}-* "$package/licenses/"

fetch libheif
cmake -S libheif -B build/native -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DENABLE_PLUGIN_LOADING=OFF -DWITH_DAV1D=OFF -DWITH_SvtEnc=OFF -DWITH_RAV1E=OFF \
    -DCMAKE_INSTALL_PREFIX="$PWD/build/prefix" \
    -DPKG_CONFIG_USE_CMAKE_PREFIX_PATH=ON \
    -DCMAKE_PREFIX_PATH="$prefix" -DCMAKE_IGNORE_PATH="$prefix/lib/cmake/AOM" \
    -DX265_LIBRARY="$prefix/lib/libx265.dll.a" -DAOM_LIBRARY="$prefix/lib/libaom.dll.a" \
    -DCMAKE_CXX_FLAGS_INIT="-include stdlib.h" \
    -DCMAKE_DLL_NAME_WITH_SOVERSION=OFF -DPLUGIN_DIRECTORY= \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 2>&1 | tee _configure.log
bash "$root/tests/check-configure.sh" _configure.log
cmake --build build/native
cmake --install build/native

echo "$LIBHEIF_VERSION" > "$package/LIBVERSION"
cp -R build/prefix/include "$package/"
cp build/prefix/bin/{libheif.dll,heif-enc.exe,heif-info.exe} "$package/bin/"
cp build/prefix/bin/heif-convert.exe "$package/bin/heif-dec.exe"
cp libheif/COPYING "$package/licenses/libheif-COPYING"

# Generate a COFF import library for extensions built with MSVC.
echo EXPORTS > build/heif.def
llvm-readobj --coff-exports "$package/bin/libheif.dll" |
    awk '/Name: heif_/ {sub(/\r$/, ""); print $2}' >> build/heif.def
grep -qx heif_get_version build/heif.def
llvm-dlltool -m "$machine" -D libheif.dll -d build/heif.def -l "$package/lib/heif.lib"

# Only the toolchain runtimes and zlib may come from MSYS2.
pending=("$package"/bin/*)
while (( ${#pending[@]} )); do
    imports=$(llvm-readobj --coff-imports "${pending[@]}" |
        awk '/^  Name:/ {sub(/\r$/, ""); print $2}' | sort -u)
    pending=()
    for dll in $imports; do
        if [[ -f "$package/bin/$dll" ]]; then
            continue
        fi
        if [[ -f "$prefix/bin/$dll" ]]; then
            cp "$prefix/bin/$dll" "$package/bin/"
            pending+=("$package/bin/$dll")
        elif [[ -f "$MINGW_PREFIX/bin/$dll" ]]; then
            case "${dll,,}" in
                libc++.dll|libunwind.dll|libwinpthread-1.dll|zlib1.dll|libz-1.dll) ;;
                *) echo "Unexpected MSYS2 dependency: $dll" >&2; exit 1 ;;
            esac
            path="$MINGW_PREFIX/bin/$dll"
            cp "$path" "$package/bin/"
            pending+=("$package/bin/$dll")
            owner=$(pacman -Qqo "$path")
            while read -r notice; do
                if [[ "$notice" == */share/licenses/* && -f "$notice" ]]; then
                    cp "$notice" "$package/licenses/$owner-${notice##*/}"
                fi
            done < <(pacman -Qlq "$owner")
        fi
    done
done

for dll in "$prefix"/bin/*{x265,de265,aom,png,jpeg}*.dll; do
    cmp "$dll" "$package/bin/${dll##*/}"
done
