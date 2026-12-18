# libheif_binary

Prebuilt libheif and its codec libraries for Python packages that read and write
HEIF and AVIF images. The package bundles native libraries and the `heif-enc`,
`heif-dec` and `heif-info` commands, with a small Python API for loading libheif.
It does not provide Python image objects or bindings to the full libheif API.


## Supported platforms and Python versions

Requires Python **3.6 or newer** and a wheel matching your operating system
and architecture.

| Platform | Minimum system requirement | Architectures |
| --- | --- | --- |
| Linux, glibc (`manylinux_2_28`) | glibc 2.28 (Ubuntu 18.10, Debian 10) | x86_64, aarch64 |
| Linux, musl (`musllinux_1_2`) | musl 1.2 (Alpine 3.13) | x86_64, aarch64 |
| macOS | macOS 11 | x86_64, arm64; combined universal2 wheel |
| Windows | 64-bit | AMD64, ARM64 |

Compatibility and test coverage are distinct:

| Build | Python versions checked by CI |
| --- | --- |
| Linux, glibc | CPython 3.9, 3.14 and 3.14 free-threaded; PyPy interpreters included in the build image |
| Linux, musl | CPython 3.9, 3.14 and 3.14 free-threaded |
| macOS, including both universal2 architectures | CPython 3.12 |
| Windows, AMD64 and ARM64 | CPython 3.12 |


## Installation

Install the package:

```sh
pip install libheif_binary
```

The native libraries and CLI tools are bundled in the wheel. You do not need
to install libheif or its codecs separately.


## Package version

The package version is `<libheif version>.<packaging revision>`.
See [Revisions](#revisions) for packaging changes.


## Python API

`get_version_str()` returns the bundled libheif version as a string, such as
`"1.17.6"`. `get_version()` returns it as an integer tuple, such as
`(1, 17, 6)`.

`get_build_config()` returns cffi compiler and linker arguments for the bundled
headers and library:

```python
from cffi import FFI
from libheif_binary import get_build_config

ffi = FFI()
ffi.set_source("_libheif", "#include <libheif/heif.h>", **get_build_config())
```

`get_executable(name)` returns an absolute path to `heif-enc`, `heif-dec` or
`heif-info`.

Preload the bundled library before importing a Python
extension linked against libheif:

```python
from libheif_binary import load_library

_libheif_handle = load_library()
from your_package import _libheif_cffi
```

Replace `your_package._libheif_cffi` with your extension module. Keep the returned
`ctypes.CDLL` object alive until the extension has finished importing. Linux
and macOS use `RTLD_GLOBAL`. Windows loads `bin/libheif.dll` alongside the
codec DLLs and provides `lib/heif.lib` for MSVC.


## Command-line tools

Installation adds these commands to the Python environment:

| Command | Purpose |
| --- | --- |
| `heif-enc` | Encode images as HEIF or AVIF |
| `heif-dec` | Decode HEIF or AVIF images, including PNG and JPEG output |
| `heif-info` | Inspect image metadata and container information |

Use `--help` for the options supported by the bundled libheif version:

```sh
heif-enc --help
heif-dec --help
heif-info --help
```

By default, these commands start a Python wrapper that executes the native tool.
On Windows, run the executables in `libheif_binary/bin` directly to bypass
the wrappers. On Linux and macOS, replace the wrappers in the
installed environment with relative symlinks:

```sh
libheif-link-cli
```

This is optional and requires write access to the environment's scripts directory.
Run it again after reinstalling or upgrading the package.


## Building wheels

Run the following commands from the repository root. Wheels are saved in `dist/`.
All platforms build libheif and its codecs from the source archives pinned
by version and SHA-256 in `versions/*.env`.

### Updating dependencies

With Bash, `curl`, `jq`, authenticated GitHub CLI (`gh`), `tar` and `shasum`
installed, check for stable releases and update the pinned versions and SHA-256 sums:

```sh
make -C versions
```

To check just one library, run, for example, `make -C versions libheif.env`.
x264 is excluded from the default updates; update it explicitly with
`make -C versions x264.env`.


### Linux

With Docker running, build for glibc or musl:

```sh
make -C linux manylinux
make -C linux musllinux
```

To select an architecture, add `ARCH=amd64` or `ARCH=arm64`:

```sh
make -C linux manylinux ARCH=arm64
```

Each build tests the installed wheel before exporting it.

### macOS

Build with Python (3.12 tested) and the Xcode command-line tools:

```sh
make -C macos
```

The wheel targets the current architecture. To merge two wheels of the same
version, place the arm64 and x86_64 wheels in `wheels/` at the repository root.
On Apple Silicon with Rosetta and a universal2 Python, run:

```sh
make -C macos universal2
make -C macos test-universal2 ARCH=arm64
make -C macos test-universal2 ARCH=x86_64
```

The test targets also work with an existing universal2 wheel in `dist/`.

### Windows

Use MSYS2 CLANG64 for AMD64 or CLANGARM64 for ARM64. MSYS2 supplies the
toolchain, runtime libraries and zlib. The build packages the locally
compiled codec DLLs alongside libheif.
In the matching MSYS2 shell, install the build dependencies and point Make
at a native Windows Python interpreter. The CFFI test requires MSVC.

```sh
pacman -S --needed make curl tar perl diffutils pactoys
pacboy -S --needed toolchain:p cmake:p ninja:p llvm:p pkgconf:p zlib:p
if [ "$MSYSTEM" = CLANG64 ]; then pacboy -S --needed nasm:p; fi
make -C windows PYTHON=/c/Python312/python.exe
```


## Releases

Run **Wheels** manually in GitHub Actions to build and test all platforms
without publishing.

Run it on `main` before tagging multiple libheif versions so the tag builds
can reuse the Docker layers on Linux and the compiled codecs on macOS and
Windows. Changing only the libheif version keeps the codec cache valid.

For a release, push a new tag of the form `v<libheif version>.<revision>`.
Use `LIBHEIF_VERSION` from `versions/libheif.env` and `REVISION` from `setup.py`.
The same workflow builds, tests and attests four Linux wheels, one macOS
universal2 wheel and two Windows wheels. It checks the files against the
tag before publishing them to PyPI. The individual macOS builds are used
only to produce the universal2 wheel.

Configure the PyPI trusted publisher for `homm/py-libheif-binary`,
workflow `Wheels.yaml` and GitHub environment `pypi`.


## Testing

Install development dependencies and run lint and unit tests from the repository root:

```sh
pip install --group dev
make check
```

All three platforms check the CMake configuration, test the installed wheel
in an isolated environment and compile a CFFI extension against its headers.
To repeat the checks on an installed package in a disposable environment
with a C compiler, run:

```sh
python -m pip install cffi setuptools
python tests/smoke.py /path/to/example.heic
python tests/smoke_cffi.py
```

Use `examples/example.heic` from the pinned libheif source release.


## Bundled libraries and licenses

The package includes `libheif`, `x265`, `libde265`, `libaom`, `libsharpyuv`,
`libpng` and `libjpeg-turbo`.

| Format | Encoders | Decoders |
| --- | --- | --- |
| HEVC / HEIC | x265 | libde265 |
| AV1 / AVIF | libaom | libaom |
| JPEG in HEIF | libjpeg-turbo | libjpeg-turbo |

HEIC and AVIF support 8-, 10- and 12-bit encoding and decoding.

See [ROADMAP.md](ROADMAP.md) for the proposed extended bundle.

License and patent notices for bundled dependencies are included in the
installed package's `libheif_binary/licenses/` directory.


## Revisions

### Revision 5

- Add Windows wheels for AMD64 and ARM64.
- Update libaom from 3.15.2 to 3.15.3.
- Update libjpeg-turbo from 3.2.0 to 3.2.2.

### Revision 4

- Disable x264.
- Enable JPEG-in-HEIF encoding and decoding with libjpeg-turbo.
- Enable 10- and 12-bit encoding for x265.

### Revision 3

- Update libaom from 3.15.1 to 3.15.2.
- Preserve ordinary symbol tables in all built libraries while excluding debug information.
- Restore compiler optimization for SharpYUV.
- Use shared SharpYUV libraries.
- Bundle source-built libpng 1.6.59 and libjpeg-turbo 3.2.0 on Linux.

### Revision 2

- Bundle libheif headers with `LIBHEIF_PLUGIN_DIRECTORY` set to an empty string.
- Add `get_build_config()` and expose bundled executable paths.

### Revision 1

- Include README in wheels.

### Revision 0

- Bundle libheif, CLI tools, and codec libraries: x264 build 165 (commit
  `0480cb05fa18`), x265 4.2, libde265 1.1.3, libaom 3.15.1, and SharpYUV from
  libwebp 1.6.0.
- Provide library preloading and `libheif-link-cli` for replacing CLI wrappers with symlinks.
