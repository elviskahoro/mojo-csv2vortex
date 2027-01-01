"""csv2vortex: convert a CSV file to a Vortex file.

    csv2vortex [--overwrite] <input.csv> <output.vortex>

The output is written to `<output>.tmp.vortex` first and renamed into place
only on success, so a failed conversion never leaves a partial output and
never touches an existing one. Vortex writes are themselves atomic
(Quixote publishes only after the footer is written); the temp+rename here
keeps that guarantee at the CLI level regardless of writer internals.

Build: `pixi run build` (see scripts/build.sh). The Quixote Python module
must be source-built with Vortex enabled first:
scripts/build_quixote_vortex.sh.
"""

from std.os import getenv
from std.python import Python
from std.sys import argv

from csv2vortex.cli import Options, parse_args, tmp_output_path
from csv2vortex.convert import convert_csv


def _exists(path: String) -> Bool:
    try:
        with open(path, "r") as f:
            pass
        return True
    except:
        return False


def main() raises:
    var raw = argv()
    var args = List[String]()
    for i in range(1, len(raw)):
        args.append(String(raw[i]))

    var opts: Options
    try:
        opts = parse_args(args)
    except e:
        print(String(e))
        raise

    if not _exists(opts.input):
        raise Error("csv2vortex: input not found: " + opts.input)
    if _exists(opts.output) and not opts.overwrite:
        raise Error(
            "csv2vortex: output already exists (pass --overwrite to replace): "
            + opts.output
        )

    # The embedded-Python module lives in python/ in the source tree; allow
    # an explicit override, else default to ./python relative to the CWD.
    var py_path = getenv("CSV2VORTEX_PYTHONPATH", "python")
    var sys_mod = Python.import_module("sys")
    _ = sys_mod.path.insert(0, py_path)

    var tmp = tmp_output_path(opts.output)
    convert_csv(opts.input, tmp)

    # Atomic publish: same directory, same filesystem.
    var os_mod = Python.import_module("os")
    try:
        _ = os_mod.replace(tmp, opts.output)
    except e:
        _ = os_mod.unlink(tmp)
        raise Error("csv2vortex: failed to publish output: " + String(e))

    print("csv2vortex: wrote " + opts.output)
