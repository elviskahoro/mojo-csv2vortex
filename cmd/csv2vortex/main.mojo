"""Csv2vortex: convert a CSV file to a Vortex file.

    csv2vortex [--overwrite] <input.csv> <output.vortex>

The output is written to `<output>.tmp.vortex` first and renamed into place
only on success, so a failed conversion never leaves a partial output and
never touches an existing one. Vortex writes are themselves atomic
(Quixote publishes only after the footer is written); the temp+rename here
keeps that guarantee at the CLI level regardless of writer internals.

Build: `pixi run build` (see scripts/build.sh). Run the binary under
`pixi run` (its embedded Python is the pixi environment's interpreter):
`pixi run csv2vortex <input.csv> <output.vortex>`. The Quixote Python
module must be source-built with Vortex enabled first:
scripts/build_quixote_vortex.sh.
"""

from std.os import getenv
from std.python import Python
from std.sys import argv, exit

from csv2vortex.cli import Options, parse_args, tmp_output_path, usage
from csv2vortex.convert import convert_csv


def _exists(path: String) -> Bool:
    try:
        with open(path, "r") as f:
            pass
        return True
    except:
        return False


def _python_path(argv0: String) raises -> String:
    """Locate the embedded-Python module dir (`python/` in the source tree).

    Override with CSV2VORTEX_PYTHONPATH; else derive from the binary path
    (`build/csv2vortex-bin` -> `<root>/python`); else fall back to ./python.
    """
    var override = getenv("CSV2VORTEX_PYTHONPATH", "")
    if override != "":
        return override
    var os_mod = Python.import_module("os")
    var exe_dir = String(os_mod.path.dirname(os_mod.path.abspath(argv0)))
    var cands = List[String]()
    cands.append(exe_dir + "/../python")
    cands.append(exe_dir + "/python")
    for i in range(len(cands)):
        if _exists(cands[i] + "/csv2vortex/convert.py"):
            return cands[i]
    return String("python")


def _run(opts: Options) raises:
    if not _exists(opts.input):
        raise Error("csv2vortex: input not found: " + opts.input)
    if _exists(opts.output) and not opts.overwrite:
        raise Error(
            "csv2vortex: output already exists (pass --overwrite to replace): "
            + opts.output
        )

    var py_path = _python_path(String(argv()[0]))
    var sys_mod = Python.import_module("sys")
    _ = sys_mod.path.insert(0, py_path)

    var os_mod = Python.import_module("os")
    var tmp = tmp_output_path(opts.output)
    try:
        convert_csv(opts.input, tmp)
    except e:
        try:
            _ = os_mod.unlink(tmp)
        except:
            pass
        raise Error(String(e))  # convert_csv already prefixes

    # Atomic publish: same directory, same filesystem.
    try:
        _ = os_mod.replace(tmp, opts.output)
    except e:
        try:
            _ = os_mod.unlink(tmp)
        except:
            pass
        raise Error("csv2vortex: failed to publish output: " + String(e))

    print("csv2vortex: wrote " + opts.output)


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
        _run(opts)
    except e:
        print(String(e))
        exit(1)
