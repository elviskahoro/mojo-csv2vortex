"""Round-trip test: sample.csv -> .vortex -> read back, schema + rows match.

Skipped unless a Vortex-enabled Quixote is importable (build it with
scripts/build_quixote_vortex.sh and set QUIXOTE_TEST_VORTEX=1), so a plain
`pixi run test` on a machine without the heavy Rust/C++ build stays green
but says so. CI sets the env var after building Quixote.
"""

import os
from pathlib import Path

import pytest

pytestmark = pytest.mark.skipif(
    os.environ.get("QUIXOTE_TEST_VORTEX") != "1",
    reason="set QUIXOTE_TEST_VORTEX=1 after scripts/build_quixote_vortex.sh",
)

SAMPLE = Path(__file__).resolve().parents[1] / "sample.csv"


def test_round_trip(tmp_path):
    import quixote as qe

    from csv2vortex.convert import convert_csv

    out = tmp_path / "sample.vortex"
    result = convert_csv(str(SAMPLE), str(out))

    assert result["rows"] == 4
    assert result["columns"] == ["region", "amount", "active", "day"]

    table = qe.scan_vortex(out).to_arrow()
    assert table.num_rows == 4
    assert table.column("region").to_pylist() == ["east", "west", "east", "west"]
    assert table.column("amount").to_pylist() == [120, 75, 30, 200]
    assert table.column("active").to_pylist() == [True, False, True, True]


def test_missing_input(tmp_path):
    from csv2vortex.convert import convert_csv

    with pytest.raises(ValueError, match="not found"):
        convert_csv(str(tmp_path / "nope.csv"), str(tmp_path / "x.vortex"))
