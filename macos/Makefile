SHELL := /bin/bash
.DEFAULT_GOAL := wheel
.DELETE_ON_ERROR:

include ../versions/*.env venv.env

JOBS = $(shell sysctl -n hw.physicalcpu)
ARCH ?= $(shell uname -m)

.PHONY: libs x264 x265 de265 aom sharpyuv libpng libjpeg libheif
libs: x265 de265 aom libpng libjpeg
x264: build/x264-$(X264_BUILD).done
x265: build/x265-$(X265_VERSION).done
de265: build/de265-$(DE265_VERSION).done
aom: build/aom-$(AOM_VERSION).done
sharpyuv: build/sharpyuv-$(WEBP_VERSION).done
libpng: build/libpng-$(LIBPNG_VERSION).done
libjpeg: build/libjpeg-$(LIBJPEG_VERSION).done
libheif: build/libheif-$(LIBHEIF_VERSION).done

sources/x264-$(X264_BUILD).tar.gz: ../versions/x264.env
sources/x265-$(X265_VERSION).tar.gz: ../versions/x265.env
sources/de265-$(DE265_VERSION).tar.gz: ../versions/de265.env
sources/aom-$(AOM_VERSION).tar.gz: ../versions/aom.env
sources/webp-$(WEBP_VERSION).tar.gz: ../versions/webp.env
sources/libpng-$(LIBPNG_VERSION).tar.gz: ../versions/libpng.env
sources/libjpeg-$(LIBJPEG_VERSION).tar.gz: ../versions/libjpeg.env
sources/libheif-$(LIBHEIF_VERSION).tar.gz: ../versions/libheif.env

sources/%.tar.gz: PREFIX = $(shell printf '%s' '$(firstword $(subst -, ,$*))' | tr '[:lower:]' '[:upper:]')
sources/%.tar.gz: URL = $($(PREFIX)_URL)
sources/%.tar.gz: SHA256 = $($(PREFIX)_SHA256)

sources/%.tar.gz: | sources
	@set -euo pipefail; \
	if ! printf '%s  %s\n' "$(SHA256)" "$@" | sha256sum -c - >/dev/null 2>&1; then \
		curl -fL "$(URL)" -o "$@"; \
		printf '%s  %s\n' "$(SHA256)" "$@" | sha256sum -c -; \
	fi; \
	touch "$@"

sources/nasm-$(NASM_VERSION).zip: venv.env | sources
	@set -euo pipefail; \
	if ! printf '%s  %s\n' "$(NASM_SHA256)" "$@" | sha256sum -c - >/dev/null 2>&1; then \
		curl -fL "$(NASM_URL)" -o "$@"; \
		printf '%s  %s\n' "$(NASM_SHA256)" "$@" | sha256sum -c -; \
	fi; \
	touch "$@"

sources:
	mkdir -p "$@"

build/venv: sources/nasm-$(NASM_VERSION).zip venv.env
	set -euo pipefail; \
	trap 'rm -rf "$@"' ERR; \
	python3 -m venv "$@"; \
	source "$@/bin/activate"; \
	unzip -p "$<" "nasm-$(NASM_VERSION)/nasm" > "$@/bin/nasm"; \
	chmod +x "$@/bin/nasm"; \
	pip install cmake==$(CMAKE_VERSION) pkgconf==$(PKGCONF_VERSION) delocate==$(DELOCATE_VERSION) wheel==$(WHEEL_VERSION); \
	touch "$@"

include codecs.mk

.PHONY: codec-key
codec-key:
	@set -eo pipefail; { \
		clang --version; \
		xcrun --sdk macosx --show-sdk-version; \
		echo "$(CMAKE_VERSION) $(NASM_SHA256)"; \
		sha256sum codecs.mk ../versions/{x265,de265,aom,webp,libpng,libjpeg}.env; \
	} | sha256sum | cut -d ' ' -f1

DEPENDENCY_PREFIXES := build/x265-$(X265_VERSION) \
    build/de265-$(DE265_VERSION) build/aom-$(AOM_VERSION) \
    build/libpng-$(LIBPNG_VERSION) build/libjpeg-$(LIBJPEG_VERSION)

define prepare_prefix
prefix="$(abspath build/prefix)"; \
rm -rf "$$prefix"; \
mkdir -p "$$prefix"; \
for dependency in $(abspath $(DEPENDENCY_PREFIXES)); do \
	cp -R "$$dependency/." "$$prefix/"; \
done;
endef

build/libheif-$(LIBHEIF_VERSION).done: sources/libheif-$(LIBHEIF_VERSION).tar.gz ../versions/libheif.env \
        $(addsuffix .done,$(DEPENDENCY_PREFIXES)) | build/venv
	@$(prepare) \
	$(prepare_prefix) \
	zlib_version=$$(sed -n 's/^#define ZLIB_VERSION "\([^"]*\)"/\1/p' "$$(xcrun --show-sdk-path)/usr/include/zlib.h"); \
	export PKG_CONFIG_PATH="$$prefix/../libpng-$(LIBPNG_VERSION)/lib/pkgconfig"; \
	printf 'Name: zlib\nDescription: macOS SDK zlib\nVersion: %s\nLibs: -lz\n' \
		"$$zlib_version" > "$$PKG_CONFIG_PATH/zlib.pc"; \
	cmake -B build \
		-DCMAKE_BUILD_TYPE=Release \
		-DENABLE_PLUGIN_LOADING=OFF \
		-DWITH_DAV1D=OFF \
		-DWITH_SvtEnc=OFF \
		-DWITH_RAV1E=OFF \
		-DCMAKE_INSTALL_PREFIX="$$target" \
		-DCMAKE_INSTALL_LIBDIR=lib \
		-DCMAKE_PREFIX_PATH="$$prefix" \
		-DCMAKE_IGNORE_PREFIX_PATH="/opt/homebrew;/usr/local" \
		. 2>&1 | tee _configure.log; \
	bash "$(abspath ../tests/check-configure.sh)" _configure.log; \
	cmake --build build -j $(JOBS); \
	cmake --install build; \
	mkdir -p "$$target/share/licenses"; \
	cp COPYING "$$target/share/licenses/libheif-COPYING"; \
	cp -R "$$target/." "$$prefix/"; \
	printf '%s\n' "$(LIBHEIF_SHA256)" > "$$stamp"

.PHONY: wheel
wheel: build/libheif-$(LIBHEIF_VERSION).done build/example.heic | build/venv
	# Prepare package files.
	@set -euo pipefail; \
	$(prepare_prefix) \
	cp -R "build/libheif-$(LIBHEIF_VERSION)/." "$$prefix/"; \
	wheel_root=build/wheel; \
	rm -rf $$wheel_root; \
	mkdir -p $$wheel_root; \
	cp -r ../libheif_binary ../pyproject.toml ../setup.py ../README.md $$wheel_root; \
	target=$$wheel_root/libheif_binary; \
	mkdir -p $$target/bin $$target/licenses $$target/include; \
	sed -n 's/^#define LIBHEIF_VERSION "\([^" ]*\)"/\1/p' \
		$$prefix/include/libheif/heif_version.h > $$target/LIBVERSION; \
	test -s $$target/LIBVERSION; \
	cp -r $$prefix/include/libheif $$target/include/; \
	sed -i '' 's/^#define LIBHEIF_PLUGIN_DIRECTORY .*/#define LIBHEIF_PLUGIN_DIRECTORY ""/' \
		$$target/include/libheif/heif_version.h; \
	cp $$prefix/share/licenses/* $$target/licenses/; \
	cp $$prefix/bin/heif-enc $$prefix/bin/heif-info $$target/bin/; \
	cp $$prefix/bin/heif-convert $$target/bin/heif-dec

	# Build the initial wheel and bundle dependencies
	@set -euo pipefail; \
	source build/venv/bin/activate; \
	platform=$$(python -c 'import platform, sysconfig; print(sysconfig.get_platform().rsplit("-", 1)[0] + "-" + platform.machine())'); \
	pip wheel ./build/wheel -w build/wheel \
		--config-settings=--build-option=--plat-name="$$platform"; \
	DYLD_LIBRARY_PATH=build/prefix/lib \
		delocate-wheel -L lib build/wheel/*.whl

	# Restore the stable libheif install ID and repack
	@set -euo pipefail; \
	source build/venv/bin/activate; \
	wheel unpack build/wheel/*.whl -d build/wheel/unpacked; \
	set -- build/wheel/unpacked/*/libheif_binary/lib/libheif.*.dylib; dylib=$$1; \
	install_name_tool -id '@rpath/libheif.1.dylib' "$$dylib"; \
	codesign --force --sign - "$$dylib"; \
	mkdir -p ../dist; \
	wheel pack build/wheel/unpacked/* -d ../dist

	bash ../tests/check-wheel.sh "../dist/$$(basename build/wheel/*.whl)" build/example.heic "$$(uname -m)"

build/example.heic: sources/libheif-$(LIBHEIF_VERSION).tar.gz
	mkdir -p build
	tar -xOf "$<" "libheif-$(LIBHEIF_VERSION)/examples/example.heic" > "$@"

.PHONY: universal2 test-universal2
universal2: build/venv
	@set -euo pipefail; \
	source build/venv/bin/activate; \
	work=$$(mktemp -d); \
	trap 'rm -rf "$$work"' EXIT; \
	wheel unpack ../wheels/*_arm64.whl -d "$$work/arm64"; \
	wheel unpack ../wheels/*_x86_64.whl -d "$$work/x86_64"; \
	for binary in "$$work"/arm64/*/libheif_binary/{bin/*,lib/*.dylib}; do \
		lipo -create "$$binary" "$$work/x86_64/$${binary#$$work/arm64/}" -output "$$binary"; \
		lipo "$$binary" -verify_arch arm64; \
		lipo "$$binary" -verify_arch x86_64; \
		codesign --force --sign - "$$binary"; \
	done; \
	wheel pack "$$work"/arm64/* -d "$$work"; \
	wheel tags --platform-tag macosx_11_0_universal2 "$$work"/*.whl; \
	mkdir -p ../dist; \
	cp "$$work"/*_universal2.whl ../dist/

test-universal2: build/example.heic
	# Run the compiler natively even under Rosetta. ARCHFLAGS selects the probe's target.
	CC="arch -$(shell uname -m) $(CC)" \
	arch -$(ARCH) /bin/bash ../tests/check-wheel.sh ../dist/*_universal2.whl "$<" $(ARCH)
