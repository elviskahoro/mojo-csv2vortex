"""Csv2vortex: convert a CSV file to a Vortex file.

    vex [--overwrite] <input.csv> [-o <output.vortex>]

The output is written to `<output>.tmp.vortex` first and renamed into place
only on success, so a failed conversion never leaves a partial output and
never touches an existing one. Vortex writes are themselves atomic
(Quixote publishes only after the footer is written); the temp+rename here
keeps that guarantee at the CLI level regardless of writer internals.

Build: `pixi run build` (see scripts/build.sh). Conversion is native only:
`libvex_bridge` (Arrow C++ CSV + Quixote Vortex, built by
scripts/build_native_bridge.sh). The binary does not link or embed Python.
"""

from std.ffi import OwnedDLHandle, c_int, external_call
from std.sys import argv, exit

from csv2vortex.bridge import convert_csv_native, open_bridge
from csv2vortex.cli import Options, cli_prog, parse_args, tmp_output_path, usage


def _exists(path: String) -> Bool:
    try:
        with open(path, "r") as f:
            pass
        return True
    except:
        return False


def _unlink(path: String) -> None:
    var p = path
    _ = external_call["unlink", c_int](p.as_c_string_span())


def _rename(src: String, dst: String) raises:
    var s = src
    var d = dst
    var rc = external_call["rename", c_int](s.as_c_string_span(), d.as_c_string_span())
    if rc != 0:
        raise Error(cli_prog() + ": failed to publish output")


def _run(opts: Options, lib: OwnedDLHandle) raises:
    if not _exists(opts.input):
        raise Error(cli_prog() + ": input not found: " + opts.input)
    if _exists(opts.output) and not opts.overwrite:
        raise Error(
            cli_prog() + ": output already exists (pass --overwrite to replace): "
            + opts.output
        )

    var tmp = tmp_output_path(opts.output)
    try:
        convert_csv_native(lib, opts.input, tmp, True)
    except e:
        _unlink(tmp)
        raise Error(String(e))

    _rename(tmp, opts.output)
    print(cli_prog() + ": wrote " + opts.output)


def main():
    var raw = argv()
    var args = List[String]()
    for i in range(1, len(raw)):
        args.append(String(raw[i]))

    if len(args) == 1 and (args[0] == "-h" or args[0] == "--help"):
        print(usage())
        exit(0)

    var opts: Options
    try:
        opts = parse_args(args)
    except e:
        print(String(e))
        exit(2)

    try:
        var lib = open_bridge(String(argv()[0]))
        _run(opts, lib)
    except e:
        print(String(e))
        exit(1)
