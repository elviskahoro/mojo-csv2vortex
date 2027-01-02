# csv2vortex

Convert CSV to [Vortex](https://github.com/spillwave-productions/vortex) files with the bundled native converter (Mojo CLI + `libvex_bridge`: Arrow C++ CSV read, Quixote Vortex write + read-back verification). No Python, pixi, or Quixote install is needed at runtime — the binary and its libraries ship inside the wheel.

```sh
pip install csv2vortex
csv2vortex input.csv                 # writes input.vortex
csv2vortex input.csv -o out.vortex
vex input.csv -o out.vortex          # same binary, short name
```

```python
from csv2vortex import convert_csv

out = convert_csv("input.csv")  # -> input.vortex
out = convert_csv("input.csv", "out.vortex")
```

Output is written to `<output>.tmp.vortex`, verified by reading it back, then renamed into place: a failed conversion leaves no partial output and never touches an existing one. An existing output is replaced only after the new file verifies (`--overwrite` is accepted as a no-op). Exit codes: `0` success/help, `2` usage error, `1` conversion/file error.

Supported platforms: macOS arm64, Linux x86_64. Arrow's CSV reader infers `string`/`int64`/`float64`/`bool`/`date`/`timestamp` columns.

Source and development: <https://github.com/elviskahoro/mojo-csv2vortex>
