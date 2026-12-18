#!/usr/bin/env bash
set -euo pipefail

root=$PWD
cd "$1"
package=libheif_binary
mkdir -p "$package"/{bin,lib,licenses}
for name in x265 de265 aom webp libpng libjpeg libheif; do
    source "$root/versions/$name.env"
    url=${name^^}_URL
    sha=${name^^}_SHA256
    curl -fsSL "${!url}" -o "$name.tar.gz"
    echo "${!sha}  $name.tar.gz" | sha256sum -c -
    mkdir "$name"
    tar -xzf "$name.tar.gz" -C "$name" --strip-components=1
done

prefix="$PWD/build/codecs"
options=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$prefix"
         -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_SHARED_LIBS=ON)

build_codec() {
    local name=$1
    shift
    cmake -S "$name" -B "build/$name" "${options[@]}" "$@"
    cmake --build "build/$name"
    cmake --install "build/$name"
}

# Link the 10- and 12-bit implementations into the 8-bit DLL.
# Read x265Version.txt for the Windows resource even when Git is absent.
x265_options=(-DENABLE_CLI=OFF -DGIT_ARCHETYPE=1)
if [[ $MSYSTEM == CLANGARM64 ]]; then
    x265_options+=(-DENABLE_ASSEMBLY=OFF)
fi
for depth in 10 12; do
    cmake -S x265/source -B "build/x265-$depth" "${options[@]}" "${x265_options[@]}" \
        -DHIGH_BIT_DEPTH=ON -DMAIN12=$((depth == 12)) -DEXPORT_C_API=OFF -DENABLE_SHARED=OFF
    cmake --build "build/x265-$depth" --target x265-static
done
build_path=$(cygpath -m "$PWD/build")
cmake -S x265/source -B build/x265 "${options[@]}" "${x265_options[@]}" \
    -DENABLE_SHARED=ON -DLINKED_10BIT=ON -DLINKED_12BIT=ON \
    -DEXTRA_LIB="$build_path/x265-10/libx265.a;$build_path/x265-12/libx265.a"
cmake --build build/x265 --target x265-static
cmake --build build/x265 --target x265-shared
cmake --install build/x265

build_codec de265 -DENABLE_ENCODER=OFF -DENABLE_DECODER=OFF \
    -DENABLE_SDL=OFF -DENABLE_SHERLOCK265=OFF
build_codec aom -DENABLE_TESTS=OFF -DENABLE_APPS=OFF -DENABLE_TOOLS=OFF \
    -DENABLE_EXAMPLES=OFF -DENABLE_DOCS=OFF
build_codec libpng -DPNG_STATIC=OFF -DPNG_TESTS=OFF -DPNG_TOOLS=OFF
build_codec libjpeg -DENABLE_STATIC=OFF -DWITH_TURBOJPEG=OFF -DWITH_TOOLS=OFF -DWITH_TESTS=OFF

# Only SharpYUV is needed from the WebP archive.
cmake -S webp -B build/webp "${options[@]}"
cmake --build build/webp --target sharpyuv
cp build/webp/*sharpyuv*.dll "$prefix/bin/"
cp build/webp/*sharpyuv.dll.a "$prefix/lib/"
mkdir -p "$prefix/include/sharpyuv"
cp webp/sharpyuv/{sharpyuv,sharpyuv_csp}.h "$prefix/include/sharpyuv/"

cp x265/COPYING "$package/licenses/x265-COPYING"
cp de265/COPYING "$package/licenses/libde265-COPYING"
cp aom/LICENSE "$package/licenses/aom-LICENSE"
cp aom/PATENTS "$package/licenses/aom-PATENTS"
cp webp/COPYING "$package/licenses/libwebp-COPYING"
cp webp/PATENTS "$package/licenses/libwebp-PATENTS"
cp libpng/LICENSE "$package/licenses/libpng-LICENSE"
cp libjpeg/LICENSE.md "$package/licenses/libjpeg-LICENSE.md"
cp libjpeg/README.ijg "$package/licenses/libjpeg-README.ijg"

cmake -S libheif -B build/native -G Ninja --preset release-noplugins \
    -DCMAKE_INSTALL_PREFIX="$PWD/build/prefix" \
    -DCMAKE_PREFIX_PATH="$prefix" -DCMAKE_IGNORE_PATH="$prefix/lib/cmake/AOM" \
    -DX265_LIBRARY="$prefix/lib/libx265.dll.a" -DAOM_LIBRARY="$prefix/lib/libaom.dll.a" \
    -DCMAKE_DLL_NAME_WITH_SOVERSION=OFF -DPLUGIN_DIRECTORY= \
    -DCMAKE_DISABLE_FIND_PACKAGE_TIFF=ON -DCMAKE_DISABLE_FIND_PACKAGE_WEBP=ON \
    -DWITH_X264=OFF -DWITH_JPEG_ENCODER=ON -DWITH_JPEG_DECODER=ON \
    -DWITH_EXAMPLE_HEIF_THUMB=OFF -DWITH_EXAMPLE_HEIF_VIEW=OFF \
    -DBUILD_DOCUMENTATION=OFF 2>&1 | tee _configure.log
bash "$root/tests/check-configure.sh" _configure.log
cmake --build build/native
cmake --install build/native

echo "$LIBHEIF_VERSION" > "$package/LIBVERSION"
cp -R build/prefix/include "$package/"
cp build/prefix/bin/{libheif.dll,heif-enc.exe,heif-dec.exe,heif-info.exe} "$package/bin/"
cp libheif/COPYING "$package/licenses/libheif-COPYING"

# Generate a COFF import library for extensions built with MSVC.
case "$MSYSTEM" in
    CLANG64) machine=i386:x86-64 ;;
    CLANGARM64) machine=arm64 ;;
esac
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

for dll in "$prefix"/bin/*{x265,de265,aom,sharpyuv,png,jpeg}*.dll; do
    cmp "$dll" "$package/bin/${dll##*/}"
done
