export MACOSX_DEPLOYMENT_TARGET := 11.0
export CFLAGS := -O3 -g0
export CXXFLAGS := -O3 -g0

# Run each build in a fresh temporary directory; install into its versioned output directory.
define prepare
set -euo pipefail; \
source build/venv/bin/activate; \
target="$(abspath $(basename $@))"; \
stamp="$(abspath $@)"; \
if [ -n "$(1)" ] && [ -f "$$stamp" ] && [ "$$(cat "$$stamp")" = "$(1)" ]; then \
	printf '\n%s\n' "Skipping $(notdir $(basename $@)): SHA256 matches the .done file"; \
	exit 0; \
fi; \
printf '\n########################\n%s\n########################\n' \
	"Compiling $(notdir $(basename $@))"; \
rm -f "$$stamp"; \
rm -rf "$$target"; \
work=$$(mktemp -d); \
trap 'rm -rf "$$work"' EXIT; \
tar xf "$(abspath $<)" --strip-components=1 -C "$$work"; \
cd "$$work";
endef

build/x264-$(X264_BUILD).done: sources/x264-$(X264_BUILD).tar.gz ../versions/x264.env | build/venv
	@$(call prepare,$(X264_SHA256)) \
	grep -q '^#define X264_BUILD $(X264_BUILD)$$' x264.h; \
	STRIP= ./configure \
		--prefix="$$target" \
		--libdir="$$target/lib" \
		--enable-shared \
		--enable-pic \
		--disable-cli \
		--disable-opencl; \
	make -j $(JOBS); \
	make install; \
	mkdir -p "$$target/share/licenses"; \
	cp COPYING "$$target/share/licenses/x264-COPYING"; \
	printf '%s\n' "$(X264_SHA256)" > "$$stamp"

# Build static and shared sequentially to avoid races in assembly generation.
build/x265-$(X265_VERSION).done: sources/x265-$(X265_VERSION).tar.gz ../versions/x265.env | build/venv
	@$(call prepare,$(X265_SHA256)) \
	x265_options=( \
		-DCMAKE_BUILD_TYPE=Release \
		-DENABLE_CLI=OFF \
		-DCMAKE_ASM_NASM_FLAGS="--pragma \"macho build_version macos,11,0\""); \
	for depth in 10 12; do \
		cmake -S source -B build-$$depth "$${x265_options[@]}" \
			-DHIGH_BIT_DEPTH=ON -DMAIN12=$$((depth == 12)) \
			-DEXPORT_C_API=OFF -DENABLE_SHARED=OFF \
			-DENABLE_PIC=ON; \
		cmake --build build-$$depth -j $(JOBS); \
	done; \
	cmake -S source -B build "$${x265_options[@]}" \
		-DCMAKE_INSTALL_PREFIX="$$target" \
		-DLIB_INSTALL_DIR=lib \
		-DHIGH_BIT_DEPTH=OFF \
		-DLINKED_10BIT=ON -DLINKED_12BIT=ON \
		-DEXTRA_LIB="$$work/build-10/libx265.a;$$work/build-12/libx265.a" \
		-DENABLE_SHARED=ON; \
	cmake --build build --target x265-static -j "$(JOBS)"; \
	cmake --build build --target x265-shared -j "$(JOBS)"; \
	cmake --install build; \
	rm "$$target/lib/libx265.a"; \
	mkdir -p "$$target/share/licenses"; \
	cp COPYING "$$target/share/licenses/x265-COPYING"; \
	printf '%s\n' "$(X265_SHA256)" > "$$stamp"

build/de265-$(DE265_VERSION).done: sources/de265-$(DE265_VERSION).tar.gz ../versions/de265.env | build/venv
	@$(call prepare,$(DE265_SHA256)) \
	cmake -S . -B build \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_INSTALL_PREFIX="$$target" \
		-DCMAKE_INSTALL_LIBDIR=lib \
		-DENABLE_ENCODER=OFF \
		-DENABLE_DECODER=OFF \
		-DENABLE_SDL=OFF \
		-DENABLE_SHERLOCK265=OFF; \
	cmake --build build -j $(JOBS); \
	cmake --install build; \
	mkdir -p "$$target/share/licenses"; \
	cp COPYING "$$target/share/licenses/libde265-COPYING"; \
	printf '%s\n' "$(DE265_SHA256)" > "$$stamp"

build/aom-$(AOM_VERSION).done: sources/aom-$(AOM_VERSION).tar.gz ../versions/aom.env | build/venv
	@$(call prepare,$(AOM_SHA256)) \
	cmake -S . -B build \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_INSTALL_PREFIX="$$target" \
		-DCMAKE_INSTALL_LIBDIR=lib \
		-DBUILD_SHARED_LIBS=ON \
		-DENABLE_TESTS=OFF \
		-DENABLE_APPS=OFF \
		-DENABLE_TOOLS=OFF \
		-DENABLE_EXAMPLES=OFF \
		-DENABLE_DOCS=OFF; \
	cmake --build build -j $(JOBS); \
	cmake --install build; \
	rm "$$target/lib/libaom.a"; \
	rm -rf "$$target/lib/cmake/AOM"; \
	mkdir -p "$$target/share/licenses"; \
	cp LICENSE "$$target/share/licenses/aom-LICENSE"; \
	cp PATENTS "$$target/share/licenses/aom-PATENTS"; \
	printf '%s\n' "$(AOM_SHA256)" > "$$stamp"

build/sharpyuv-$(WEBP_VERSION).done: sources/webp-$(WEBP_VERSION).tar.gz ../versions/webp.env | build/venv
	@$(call prepare,$(WEBP_SHA256)) \
	./configure \
		--prefix="$$target" \
		--libdir="$$target/lib" \
		--disable-everything \
		--enable-shared \
		--disable-static \
		--disable-threading; \
	make -C sharpyuv -j $(JOBS) install; \
	mkdir -p "$$target/share/licenses"; \
	cp COPYING "$$target/share/licenses/libwebp-COPYING"; \
	cp PATENTS "$$target/share/licenses/libwebp-PATENTS"; \
	printf '%s\n' "$(WEBP_SHA256)" > "$$stamp"

build/libpng-$(LIBPNG_VERSION).done: sources/libpng-$(LIBPNG_VERSION).tar.gz ../versions/libpng.env | build/venv
	@$(call prepare,$(LIBPNG_SHA256)) \
	cmake -S . -B build \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_INSTALL_PREFIX="$$target" \
		-DCMAKE_INSTALL_LIBDIR=lib \
		-DPNG_STATIC=OFF \
		-DPNG_FRAMEWORK=OFF \
		-DPNG_TESTS=OFF \
		-DPNG_TOOLS=OFF; \
	cmake --build build -j $(JOBS); \
	cmake --install build; \
	mkdir -p "$$target/share/licenses"; \
	cp LICENSE "$$target/share/licenses/libpng-LICENSE"; \
	printf '%s\n' "$(LIBPNG_SHA256)" > "$$stamp"

build/libjpeg-$(LIBJPEG_VERSION).done: sources/libjpeg-$(LIBJPEG_VERSION).tar.gz ../versions/libjpeg.env | build/venv
	@$(call prepare,$(LIBJPEG_SHA256)) \
	cmake -S . -B build \
		-DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_INSTALL_PREFIX="$$target" \
		-DCMAKE_INSTALL_LIBDIR=lib \
		-DENABLE_STATIC=OFF \
		-DWITH_TURBOJPEG=OFF \
		-DWITH_TOOLS=OFF \
		-DWITH_TESTS=OFF; \
	cmake --build build -j $(JOBS); \
	cmake --install build; \
	mkdir -p "$$target/share/licenses"; \
	cp LICENSE.md "$$target/share/licenses/libjpeg-LICENSE.md"; \
	cp README.ijg "$$target/share/licenses/libjpeg-README.ijg"; \
	printf '%s\n' "$(LIBJPEG_SHA256)" > "$$stamp"
