SHELL := /bin/bash
.DEFAULT_GOAL := wheel

PYTHON ?= python
PLATFORM ?= $(shell "$(PYTHON)" -c 'import sysconfig; print(sysconfig.get_platform().replace("-", "_"))')

.PHONY: codec-key
codec-key:
	@set -eo pipefail; { \
		pacman -Q | grep "^$(MINGW_PACKAGE_PREFIX)-"; \
		sha256sum codecs.sh ../versions/{x265,de265,aom,webp,libpng,libjpeg}.env; \
	} | sha256sum | cut -d ' ' -f1

.PHONY: wheel
wheel:
	@set -euo pipefail; \
	cd ..; \
	work=$$(mktemp -d); \
	trap 'rm -rf "$$work"' EXIT; \
	cp -R libheif_binary pyproject.toml setup.py README.md "$$work/"; \
	bash windows/build.sh "$$work"; \
	"$(PYTHON)" -m venv "$$work/venv"; \
	"$$work/venv/Scripts/python.exe" -m pip install build; \
	"$$work/venv/Scripts/python.exe" -m build --wheel "$$work"; \
	PYTHON="$(PYTHON)" bash tests/check-wheel.sh \
		"$$work"/dist/*-$(PLATFORM).whl "$$work/libheif/examples/example.heic"; \
	mkdir -p dist; \
	cp "$$work"/dist/*-$(PLATFORM).whl dist/
