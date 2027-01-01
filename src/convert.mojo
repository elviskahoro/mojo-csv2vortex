"""Mojo -> Python bridge: call csv2vortex.convert.convert_csv.

Integration decision (issue #61): Python interop, not C++ FFI. Quixote has no
CSV scan; the read side is PyArrow's CSV reader either way, and Quixote's
Python surface (`from_arrow(...).sink_vortex(...)`, `scan_vortex(...)`) is
the documented path. The Python module must come from a source build of
Quixote with Vortex enabled (see scripts/build_quixote_vortex.sh); the
standard wheels omit Vortex and fail loudly at import/scan time.
"""

from std.python import Python


def convert_csv(input_path: String, tmp_output_path: String) raises:
    """Convert `input_path` (CSV) to `tmp_output_path` (Vortex) via Python.

    Raises Error with the Python exception message on any failure (missing
    Quixote/Vortex build, CSV parse error, unsupported column type).
    """
    var py = Python.import_module("csv2vortex.convert")
    try:
        _ = py.convert_csv(input_path, tmp_output_path)
    except e:
        raise Error("csv2vortex: conversion failed: " + String(e))
