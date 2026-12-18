import sys
from importlib import import_module
from pathlib import Path

from cffi import FFI

import libheif_binary


ffi = FFI()
ffi.cdef("const char* heif_get_version(void);")
ffi.set_source("_probe", "#include <libheif/heif.h>",
               **libheif_binary.get_build_config())
extension = ffi.compile(tmpdir="build/probe")
sys.path.insert(0, str(Path(extension).parent))
handle = libheif_binary.load_library()
probe = import_module("_probe")
assert probe.ffi.string(probe.lib.heif_get_version()).decode() == (
    libheif_binary.get_version_str()
)
