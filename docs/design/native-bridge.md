# Native bridge (no Python at runtime)

## Decision

Move `vex` off `std.python` interop (#61 revisited). The shipped artifact should be a **Mojo binary** plus **native shared libraries** (Quixote Vortex + Arrow CSV), not a pixi/Python/Quixote wheel tree.

## Why Python exists today

| Step            | Today                            | Native replacement                                                        |
| --------------- | -------------------------------- | ------------------------------------------------------------------------- |
| CSV parse       | PyArrow `read_csv`               | Arrow C++ `arrow/csv` → `arrow::Table`                                    |
| Arrow → Quixote | `quixote.from_arrow`             | `quixote::FromArrow` (`Quixote::arrow`, `QUIXOTE_BUILD_ARROW_ADAPTER=ON`) |
| Vortex write    | `.sink_vortex`                   | `quixote::WriteVortex` (`<quixote/vortex.h>`, `Quixote::vortex`)          |
| Read-back check | `scan_vortex().to_arrow()`       | `quixote::ScanVortex` + `quixote::ToArrow` / row compare                  |
| CLI             | Mojo `cli.mojo` + `convert.mojo` | Unchanged; `convert.mojo` calls C API instead of `Python.import_module`   |

Quixote still has **no CSV scan**; only the CSV front-end moves from Python to Arrow C++. Everything after parse uses **Quixote’s C++ SDK** (same as [docs/user/cpp.md](https://github.com/kenn-io/quixote/blob/main/docs/user/cpp.md) and [docs/vortex.md](https://github.com/kenn-io/quixote/blob/main/docs/vortex.md)).

## Artifact shape (target)

- `vex` — `mojo build` binary, links or `dlopen`s `libvex_bridge`
- `libvex_bridge.{dylib,so}` — thin `extern "C"` wrapper around Arrow CSV + Quixote write/verify
- `libquixote_*` / Vortex FFI — from the existing pinned Quixote+Vortex CI build
- **No** `.pixi/`, **no** CPython, **no** `python -m csv2vortex` in production bundles

Bundle size drops from “whole conda env” to “query engine libraries” (still multi‑MB because Vortex/Quixote/Rust FFI are real; not because of Python).

## Build

1. Extend `scripts/build_quixote_vortex.sh` (or sibling `build_native_bridge.sh`) to enable `QUIXOTE_BUILD_ARROW_ADAPTER=ON` alongside Vortex.
2. CMake target `vex_bridge` links `Quixote::arrow`, `Quixote::vortex`, `Arrow::arrow`, `Arrow::csv`.
3. `scripts/build.sh` builds Mojo with FFI paths to `build/native/libvex_bridge`.

## Mojo boundary

Stable C API in `native/vex_capi.h`:

```c
int vex_convert_csv(const char *input_csv, const char *tmp_vortex,
                    int overwrite, char *err_buf, size_t err_buf_len);
```

`src/convert.mojo` loads `libvex_bridge` and calls this; `main.mojo` unchanged (temp file + atomic rename).

## Migration

1. ~~Land bridge + CI compile on macOS/Linux~~ **Done:** `native/vex_convert.cc`, `scripts/build_native_bridge.sh`, Mojo `bridge.mojo`.
2. ~~Switch Depot bundle~~ **Done:** `run-vex.sh` runs `csv2vortex-bin` + `bundle/lib` (libarrow + libvex_bridge); no Python in the tarball.
3. ~~Keep Python module behind `VEX_LEGACY_PYTHON=1`~~ **Done (removed):** `std.python` interop deleted from the binary (`src/convert.mojo` gone, no legacy dispatch in `main.mojo`). The `python/` package stays only as a test/CI reference; `vex` never invokes it.

## Tests

- Port round-trip assertions from `tests/python/test_convert.py` to native harness or keep one Python test only in CI for regression during migration.
- Existing `tests/test_cli.mojo` stays pure Mojo.
