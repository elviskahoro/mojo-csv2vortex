# mojo-csv2vortex

CSV-to-Vortex converter: Mojo CLI + native `libvex_bridge` (Arrow C++ CSV read, [Quixote](https://quixote.sh) Vortex write). No Python at runtime.

Tracks [elviskahoro/mojo-monorepo#61](https://github.com/elviskahoro/mojo-monorepo/issues/61).

## Usage

```sh
pixi run build          # once, after the Quixote build below
pixi run vex <input.csv> [-o <output.vortex>]
```

`pixi run vex` is a convenience wrapper; the binary itself needs only `libvex_bridge` (+ its Arrow/Quixote libs, via rpath/`DYLD_LIBRARY_PATH`/`LD_LIBRARY_PATH`) — no Python, no pixi env. Exit codes: `0` success/help, `2` usage error, `1` conversion/file error.

- Output is written to `<output>.tmp.vortex` in the same directory and renamed into place only after the write and a read-back check succeed. A failed conversion leaves no partial output and never touches an existing output file.
- An existing output is always replaced once the new file verifies; `--overwrite` is accepted as a no-op. A failed conversion never touches it.
- The written file is read back with `scan_vortex` and verified against the input's row count and column names before publishing.

## How it works

Integration path: **native C++ bridge** (#61 revisited, see `docs/design/native-bridge.md`). The `vex` binary links no Python; there is no `VEX_LEGACY_PYTHON` fallback.

- Quixote has no CSV scan, so Arrow C++ (`arrow/csv`) owns CSV parsing and type inference in `native/vex_convert.cc`; Quixote's C++ SDK (`FromArrow`/`WriteVortex`/`ScanVortex`) owns the Vortex write and read-back check.
- The Mojo binary owns CLI parsing and the atomic publish. It `dlopen`s `libvex_bridge` (`src/bridge.mojo`) and calls `vex_convert_csv`.
- The `python/` package is retained only as a test/CI reference implementation (round-trip assertions, lint gates); it is not shipped or invoked by `vex`.

```text
vex (Mojo) ── dlopen ──> libvex_bridge ──> arrow::csv::ReadCSV ──> Arrow table
                                      └─> quixote::WriteVortex(tmp)
                                      └─> quixote::ScanVortex(tmp)  (verify)
Mojo: rename(tmp, output)           (atomic publish)
```

### Type mapping and writer limits

Arrow C++'s CSV reader infers `string`, `int64`, `float64`, `bool`, `date`, and `timestamp` columns. Known Quixote/Vortex writer limits, and why they do not bite on the CSV path:

- Nested struct/list/map columns containing strings or binary are refused by the writer. CSV cannot produce nested columns; the native bridge walks the schema and fails with a column-naming error if one appears.
- `LargeUtf8`/`LargeBinary`/`LargeList` read back as the non-Large types. The CSV reader infers plain `string`, so round-trips are exact.
- Unsupported types (e.g. bit-widths the engine lacks) fail at write time with the column named in the error.

## Prerequisite: Quixote built with Vortex

The standard Quixote Python wheels and ADBC driver omit Vortex. Build from source with the Vortex component enabled (one-time, heavy: Rust + C++):

```sh
bash scripts/build_quixote_vortex.sh
```

This clones Quixote and Vortex 0.93.0 at pinned commits, installs the pinned Rust 1.99.1 toolchain under `build/quixote-vortex/`, configures CMake with `QUIXOTE_BUILD_VORTEX=ON` and `QUIXOTE_VORTEX_SOURCE=...`, runs Quixote's `vortex`-labelled C++ tests, and installs the Python module — with the same two CMake settings — into this repo's pixi environment:

Per [Quixote's Vortex docs](https://quixote.sh/vortex/): CMake accepts Linux x86-64 and macOS Apple Silicon (not Windows); Quixote has verified Linux x86-64, Apple Silicon testing is still open upstream.

Without this build, conversion fails with a "built without Vortex support" error that points back at the script.

## PyPI package

`pypkg/` builds a platform wheel (`csv2vortex`) bundling the compiled native binary and its libraries — no Python/pixi/Quixote install needed at runtime:

```sh
pip install csv2vortex   # macOS arm64 / Linux x86_64 wheels
csv2vortex input.csv -o out.vortex
python -c "from csv2vortex import convert_csv; convert_csv('input.csv')"
```

The Python side is a thin shim that execs the bundled binary (the `python/` reference package is not shipped — Vortex-enabled Quixote is not on PyPI). Build/verify on Depot via `.depot/workflows/publish-testpypi.yml` (manual; `scripts/build_wheel.sh` + clean-venv `scripts/smoke_wheel.sh` gate every wheel; TestPyPI upload behind the `publish` input + `TEST_PYPI_TOKEN` secret).

## Develop

CI is Depot only (macOS arm64, cached) — dispatch with `depot ci run --workflow .depot/workflows/ci.yml --job roundtrip-macos -f` or push and watch the GitHub check. No RWX pipelines remain for this package.

```sh
depot ci run --workflow .depot/workflows/ci.yml --job roundtrip-macos -f
pixi run build                        # build/csv2vortex-bin (Depot CI does this; local needs the pixi toolchain)
QUIXOTE_TEST_VORTEX=1                 # enables the Python round-trip test
```

## Status

Scaffold + CLI + converter core, plus `.depot/workflows/ci.yml` as the only CI (macOS arm64 round-trip with Depot Cache; RWX pipelines deleted 2027-01-02): source-builds Quixote+Vortex, runs the round-trip test enabled, converts `tests/sample.csv` end to end through the native CLI, and uploads the stripped no-Python bundle (`csv2vortex-macos-arm64`). First green round-trip run: Depot, 2027-01-01 (4/4 vortex ctests with upstream `vortex_write` mtime case excluded, Python round-trip 2 passed, CLI convert/auto-replace verified).
