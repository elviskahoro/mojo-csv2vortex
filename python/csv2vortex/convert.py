"""Convert a CSV file to a Vortex file.

Path: PyArrow CSV reader -> Arrow table -> ``quixote.from_arrow(table)
.sink_vortex(tmp)`` -> ``scan_vortex(tmp)`` read-back check.

Quixote has no CSV scan, so PyArrow owns CSV parsing and type inference
(string / int64 / float64 / bool / date / timestamp columns; nested types
cannot come out of a CSV reader). The checks below still walk the schema so
an unsupported type fails with a column-naming error here instead of a
writer-internal one.

Writer limits (Quixote Vortex docs): nested struct/list/map columns holding
strings or binary are refused by the writer (unreachable from CSV, kept as a
guard); ``LargeUtf8``/``LargeBinary``/``LargeList`` read back as the
non-Large types. PyArrow's CSV reader infers plain ``string``, so neither
limit bites on the CSV path.

Requires a source-built Quixote with Vortex enabled
(scripts/build_quixote_vortex.sh). The standard wheels omit Vortex;
``scan_vortex`` then raises ``NotImplementedError`` ("Quixote was built
without Vortex support"), which we re-raise with build instructions.
"""

from __future__ import annotations

from pathlib import Path
from typing import Any

import pyarrow as pa
from pyarrow import csv
from pyarrow.lib import ArrowInvalid

_BUILD_HINT = (
    "Quixote was built without Vortex support. Build it from source with "
    "Vortex enabled first: scripts/build_quixote_vortex.sh "
    "(standard wheels/ADBC driver omit Vortex)."
)


def _reject_unsupported(schema: pa.Schema) -> None:
    for field in schema:
        t = field.type
        if pa.types.is_struct(t) or pa.types.is_list(t) or pa.types.is_map(t):
            raise ValueError(
                f"column {field.name!r}: nested type {t} is not supported by "
                "the Vortex writer (struct/list/map with string or binary "
                "values are refused); CSV input should not produce this",
            )
        if pa.types.is_large_string(t) or pa.types.is_large_binary(t):
            raise ValueError(
                f"column {field.name!r}: large type {t} reads back as its "
                "non-Large form from Vortex; convert the column first",
            )


def convert_csv(input_path: str, tmp_output_path: str) -> dict[str, Any]:
    """Convert CSV at `input_path` to Vortex at `tmp_output_path`.

    Returns {"rows": N, "columns": [...]} from a read-back of the written
    file, so schema/row-count mismatches surface here, not later.
    Raises ValueError with a user-facing message on any expected failure.
    """
    src = Path(input_path)
    if not src.is_file():
        raise ValueError(f"input CSV not found: {input_path}")

    try:
        table = csv.read_csv(src)
    except ArrowInvalid as e:
        raise ValueError(f"failed to parse CSV {input_path}: {e}") from e

    _reject_unsupported(table.schema)

    try:
        import quixote as qe
    except ImportError as e:
        raise ValueError(f"{_BUILD_HINT} (quixote is not importable: {e})") from e

    try:
        qe.from_arrow(table).sink_vortex(tmp_output_path, overwrite=True)
    except NotImplementedError as e:
        raise ValueError(f"{_BUILD_HINT} ({e})") from e
    except Exception as e:
        raise ValueError(
            f"failed to write Vortex file {tmp_output_path}: {e}",
        ) from e

    try:
        back = qe.scan_vortex(tmp_output_path).to_arrow()
    except NotImplementedError as e:
        raise ValueError(f"{_BUILD_HINT} ({e})") from e
    except Exception as e:
        raise ValueError(
            f"failed to read back Vortex file {tmp_output_path}: {e}",
        ) from e

    if back.num_rows != table.num_rows:
        raise ValueError(
            f"round-trip row count mismatch: wrote {table.num_rows} rows, "
            f"read back {back.num_rows}",
        )
    if [f.name for f in back.schema] != [f.name for f in table.schema]:
        raise ValueError(
            f"round-trip schema mismatch: wrote {[f.name for f in table.schema]}, "
            f"read back {[f.name for f in back.schema]}",
        )
    return {"rows": back.num_rows, "columns": [f.name for f in back.schema]}
