"""Load libvex_bridge and call vex_convert_csv (native CSV -> Vortex)."""

from std.ffi import OwnedDLHandle, c_int
from std.os import getenv
from std.sys.info import CompilationTarget


def _shared_lib_name() -> String:
    if CompilationTarget.is_macos():
        return "libvex_bridge.dylib"
    return "libvex_bridge.so"


def _dirname(path: String) -> String:
    var bytes = path.as_bytes()
    var slash = -1
    for i in range(len(bytes)):
        if bytes[i] == 47:
            slash = i
    if slash < 0:
        return String(".")
    return String(path[byte=0:slash])


def _file_exists(path: String) -> Bool:
    try:
        with open(path, "r") as _:
            pass
        return True
    except:
        return False


def open_bridge(argv0: String) raises -> OwnedDLHandle:
    var override = getenv("VEX_BRIDGE_LIB", "")
    if override != "":
        return OwnedDLHandle(override)

    var base = _dirname(argv0)
    var lib = _shared_lib_name()
    var cands = List[String]()
    cands.append(base + "/../build/" + lib)
    cands.append(base + "/build/" + lib)
    cands.append(base + "/../lib/" + lib)
    cands.append(base + "/lib/" + lib)
    cands.append(String("build/") + lib)
    for i in range(len(cands)):
        if _file_exists(cands[i]):
            return OwnedDLHandle(cands[i])
    raise Error(
        "vex: "
        + lib
        + " not found (run scripts/build_quixote_vortex.sh and "
        + "scripts/build_native_bridge.sh, or set VEX_BRIDGE_LIB)"
    )


def _cstr(mut s: String) -> Int:
    return Int(s.as_c_string_span().ptr())


def _cstr0(addr: Int) -> String:
    if addr == 0:
        return String("conversion failed")
    var p = Pointer[mut=False, UInt8, MutUntrackedOrigin](unsafe_from_address=addr)
    var n = 0
    while p[unsafe_offset=n] != 0:
        n += 1
    if n == 0:
        return String("conversion failed")
    var out = List[UInt8]()
    for i in range(n):
        out.append(p[unsafe_offset=i])
    return String(unsafe_from_utf8=Span(out))


def convert_csv_native(
    lib: OwnedDLHandle, input_path: String, tmp_output_path: String, overwrite: Bool
) raises:
    var err = List[UInt8](length=4096, fill=0)
    var inp = input_path
    var out = tmp_output_path
    var ow = c_int(1 if overwrite else 0)
    var rc = lib.call["vex_convert_csv", c_int](
        _cstr(inp),
        _cstr(out),
        ow,
        Int(err.unsafe_ptr()),
        Int(len(err)),
    )
    _ = inp.byte_length()
    _ = out.byte_length()
    if rc != 0:
        raise Error("csv2vortex: conversion failed: " + _cstr0(Int(err.unsafe_ptr())))