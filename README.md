# mojo-csv2vortex

CSV-to-Vortex converter written in Mojo, using [Quixote](https://quixote.sh)
(C++20 Arrow query engine) for the Vortex write and PyArrow for CSV reading.

Tracks [elviskahoro/mojo-monorepo#61](https://github.com/elviskahoro/mojo-monorepo/issues/61).

## Usage

```sh
pixi run build          # once, after the Quixote build below
pixi run csv2vortex [--overwrite] <input.csv> <output.vortex>
```

Run it under `pixi run`: the binary's embedded Python is the pixi
environment's interpreter (running the bare binary outside it crashes in
the Python C-API). Exit codes: `0` success/help, `2` usage error,
`1` conversion/file error.

- Output is written to `<output>.tmp.vortex` in the same directory and
  renamed into place only after the write and a read-back check succeed.
  A failed conversion leaves no partial output and never touches an
  existing output file.
- Without `--overwrite`, an existing output is an error.
- The written file is read back with `scan_vortex` and verified against the
  input's row count and column names before publishing.

## How it works

Integration path chosen: **Python interop** (not C++ FFI).

- Quixote has no CSV scan. Its Python surface is `from_arrow(table)
  .sink_vortex(path)` / `scan_vortex(path)`, so PyArrow owns CSV parsing
  and type inference either way; FFI would only add a C++ shim layer.
- The Mojo binary owns CLI parsing, the overwrite check, and the atomic
  publish. It calls `csv2vortex.convert.convert_csv` in `python/` via
  Mojo's embedded-Python interop (`std.python.Python`).

```text
csv2vortex (Mojo) ── Python interop ──> pyarrow.csv.read_csv ──> Arrow table
                                      └─> quixote.from_arrow(...).sink_vortex(tmp)
                                      └─> quixote.scan_vortex(tmp)  (verify)
Mojo: os.replace(tmp, output)         (atomic publish)
```

### Type mapping and writer limits

PyArrow's CSV reader infers `string`, `int64`, `float64`, `bool`, `date`,
and `timestamp` columns. Known Quixote/Vortex writer limits, and why they
do not bite on the CSV path:

- Nested struct/list/map columns containing strings or binary are refused
  by the writer. CSV cannot produce nested columns; `convert.py` still
  walks the schema and fails with a column-naming error if one appears.
- `LargeUtf8`/`LargeBinary`/`LargeList` read back as the non-Large types.
  The CSV reader infers plain `string`, so round-trips are exact.
- Unsupported types (e.g. bit-widths the engine lacks) fail at write time
  with the column named in the error.

## Prerequisite: Quixote built with Vortex

The standard Quixote Python wheels and ADBC driver omit Vortex. Build from
source with the Vortex component enabled (one-time, heavy: Rust + C++):

```sh
bash scripts/build_quixote_vortex.sh
```

This clones Quixote and Vortex 0.93.0 at pinned commits, installs the
pinned Rust 1.99.1 toolchain under `build/quixote-vortex/`, configures
CMake with `QUIXOTE_BUILD_VORTEX=ON` and `QUIXOTE_VORTEX_SOURCE=...`, runs
Quixote's `vortex`-labelled C++ tests, and installs the Python module —
with the same two CMake settings — into this repo's pixi environment:

Per [Quixote's Vortex docs](https://quixote.sh/vortex/): CMake accepts
Linux x86-64 and macOS Apple Silicon (not Windows); Quixote has verified
Linux x86-64, Apple Silicon testing is still open upstream.

Without this build, conversion fails with a "built without Vortex support"
error that points back at the script.

## Develop

Never build or test locally on the host toolchain — use the RWX sandbox
(see `AGENTS.md`):

```sh
rwx sandbox exec -- pixi run test     # Mojo tests + Python tests
pixi run build                        # inside the sandbox: build/csv2vortex-bin
QUIXOTE_TEST_VORTEX=1                 # enables the Python round-trip test
```

## Status

Scaffold + CLI + converter core, plus `.rwx/ci.yml` and
`.depot/workflows/ci.yml`: the fast suite and the heavy
`quixote-roundtrip` task (source-builds Quixote+Vortex, runs the
round-trip test enabled, and converts `tests/sample.csv` end to end
through the CLI). First green round-trip run: Depot, 2027-01-01
(4/4 vortex ctests with upstream `vortex_write` mtime case excluded,
Python round-trip 2 passed, CLI convert/refuse/overwrite verified).
Roborev/Pullfrog configs adopted from the scaffold templates.
Remaining follow-ups: mojo-check/trunk adoption via
`scripts/scaffold-mojo/`.
