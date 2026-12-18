# Install the codecs and their licenses into a reusable prefix.
for name in x265 de265 aom webp libpng libjpeg; do
    fetch "$name"
done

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

mkdir -p "$prefix/licenses"
cp x265/COPYING "$prefix/licenses/x265-COPYING"
cp de265/COPYING "$prefix/licenses/libde265-COPYING"
cp aom/LICENSE "$prefix/licenses/aom-LICENSE"
cp aom/PATENTS "$prefix/licenses/aom-PATENTS"
cp webp/COPYING "$prefix/licenses/libwebp-COPYING"
cp webp/PATENTS "$prefix/licenses/libwebp-PATENTS"
cp libpng/LICENSE "$prefix/licenses/libpng-LICENSE"
cp libjpeg/LICENSE.md "$prefix/licenses/libjpeg-LICENSE.md"
cp libjpeg/README.ijg "$prefix/licenses/libjpeg-README.ijg"
