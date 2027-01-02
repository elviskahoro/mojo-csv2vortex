# Agent instructions — mojo-csv2vortex

CSV-to-Vortex converter: Mojo CLI + native libvex_bridge (Arrow C++ CSV + Quixote Vortex). No Python at runtime. Tracks elviskahoro/mojo-monorepo#61.

## Builds run on Depot only — no RWX

Maintainer decision (2027-01-02): this package does not use RWX. The whole `.rwx/` directory (pipelines, sandbox, roborev/pullfrog gates) was deleted; do not re-add it. Builds/tests run on Depot CI (`.depot/workflows/ci.yml`, macOS arm64 job with Depot Cache) — dispatch it with `depot ci run`, or just push and watch the GitHub check `csv2vortex-ci / quixote+vortex round-trip (macos arm64)`. Do not run `rwx sandbox`/`rwx run` for this package. (The monorepo-root RWX rules no longer apply here; this section wins for mojo-csv2vortex.)

```bash
depot ci run --workflow .depot/workflows/csv2vortex-ci.yml --job roundtrip-macos -f   # from monorepo root
depot ci run --workflow .depot/workflows/ci.yml --job roundtrip-macos -f               # from the standalone repo
depot ci logs <job-id>                                                                  # follow/inspect a run
```

## Layout

- `cmd/csv2vortex/main.mojo` — CLI: temp path, atomic publish (existing output always replaced after verification; `--overwrite` is a no-op).
- `src/cli.mojo` — pure arg parsing (unit-tested, no I/O).
- `src/bridge.mojo` — `dlopen` `libvex_bridge`, call `vex_convert_csv`. (The old `src/convert.mojo` Python bridge is deleted; the binary links no Python.)
- `python/csv2vortex/convert.py` — PyArrow CSV read + Quixote `sink_vortex` write + `scan_vortex` read-back verification.
- `scripts/build_quixote_vortex.sh` — pinned source build of Quixote with Vortex 0.93.0 / Rust 1.99.1. Heavy; run on Depot macOS (cached), not a laptop loop. Builds with `-DQUIXOTE_DEVELOPER_MODE=OFF` (the `dev` preset otherwise requires ccache + mold + 50 GiB free for its workspace check).
- `.depot/workflows/ci.yml` — the only CI: macOS arm64 round-trip + stripped no-Python bundle artifact, Depot-Cached build tree. Reaches upstream via the subtree graft below.
- `pypkg/` — PyPI wheel source (name `csv2vortex`; distinct from the root lint project `csv2vortex-python`): thin Python shim (`convert_csv` + `csv2vortex`/`vex` console scripts) over the bundled native binary. Ships per the mojo-python-extensions skill's malloy shape (platform wheel bundling the host binary + libs), not the reference `python/` package — the Vortex-enabled Quixote is not installable from PyPI, so the wheel has no pyarrow/quixote deps and execs `_binary/bin/csv2vortex-bin` with `VEX_BRIDGE_LIB`/`LD_LIBRARY_PATH` pointed at `_binary/lib/`. Version must match `pixi.toml`/root `pyproject.toml` (build_wheel.sh asserts).
- `scripts/build_wheel.sh` — stages `bundle/` (from `prepare_portable_bundle.sh`) into `pypkg/csv2vortex/_binary/` and builds the platform wheel (`macosx_11_0_arm64` / `manylinux_2_28_x86_64` via generated setup.cfg plat-name + `python -m build`); staged binaries are gitignored. `scripts/smoke_wheel.sh` — clean-venv gate: fresh venv (no pixi/Mojo on PATH), pip-install wheel, convert `tests/sample.csv` via API + console script.
- `.depot/workflows/publish-testpypi.yml` — manual only: macOS arm64 + Linux x86_64 jobs (full round-trip → bundle → wheel → smoke → `twine check`), artifacts per platform; `publish` job (TestPyPI, `environment: testpypi`) runs only with `publish=true` input and fails closed without the `TEST_PYPI_TOKEN` repo secret (not yet set — set it on the standalone repo to enable uploads).

## Gotchas

- Standard Quixote wheels omit Vortex. If `scan_vortex` raises NotImplementedError ("built without Vortex support"), the wrong wheel is loaded — check `qe.__file__`, then rebuild via the script.
- Quixote has no CSV scan; PyArrow owns CSV parsing. Do not add a C++ FFI path without re-deciding the integration question in issue #61.
- The Mojo binary links no Python (no `std.python` import anywhere under `src/`/`cmd/`): it runs bare outside pixi as long as `libvex_bridge` and its Arrow/Quixote libs resolve (rpath or `DYLD_LIBRARY_PATH`/`LD_LIBRARY_PATH`, `VEX_BRIDGE_LIB` override). `pixi run vex ...` (`vortex-csv`/`csv2vortex` aliases) is only a convenience wrapper. The `python/` package remains a test/CI reference only.
- Format Mojo with `mojo format -l 88` (`pixi run format`) on Depot or a dev machine with the pinned pixi toolchain; there is no RWX sandbox anymore.

## Lint / type-check gates (scaffold-mojo adoption, #76)

Standard monorepo setup via `scripts/scaffold-mojo/` (canonical prompt at monorepo root `scripts/scaffold-mojo/prompt.md`):

- `.trunk/trunk.yaml` — mojo-check (entry points `tests/test_*.mojo:cmd/*/main.mojo`, package alias `csv2vortex=${workspace}/src` as in `scripts/build.sh`), ruff, tach, and the oss-linter-trunk baseline set. `merge.required_statuses` is empty (RWX statuses were removed with the pipelines; lint is no longer a blocking gate — run `trunk fmt --all` before committing formatted files).
- No `.rwx/` pipelines (deleted 2027-01-02): mojo-check/trunk/pyrefly configs in `.trunk/trunk.yaml` remain for local `trunk check` runs, but nothing posts RWX status checks for this package anymore. The Depot macOS job runs the test suite + round-trip; type/lint gates are advisory until re-added to Depot.
- `pyproject.toml` + `uv.lock` at the package **root** — the uv lint project (pyarrow runtime dep; dev group pins `pyrefly==1.3.1`, `pyright==1.1.414`, `tach==0.35.3`, matching `.trunk/trunk.yaml` — bump both sides together; `[tool.uv] exclude-newer` is a deliberate cooldown). Root placement is load-bearing: a `pyproject.toml` in `python/` makes tach treat that subdir as a separate project and drop its imports as non-first-party. Runtime stays pixi (`pixi.toml`); this project only syncs the lint venv. Quixote is deliberately not a uv dep (source-built with Vortex into the pixi env) — pyrefly warns on its lazy import (`missing-import = "warn"`), tach excludes it under `[external]`.
- `tach.toml` at the root — strict default-deny graph: `csv2vortex` (core, external `pyarrow`) and `python.test_convert` (entrypoints, depends on `csv2vortex`; interface exposes `convert_csv`). tach only sees top-level imports, so the test imports `convert_csv` at module level (safe: `convert.py` imports quixote lazily). Run from the package root: `uv run --frozen tach check`.
- `ruff.toml` at the root — select ALL with curated ignores; per-file carve-outs for `tests/**` and for `convert.py`'s user-facing `ValueError` messages / lazy quixote import (see comments there).

Verify pre-push by dispatching the Depot workflow (`depot ci run`, above) or let it run for real on upstream after the subtree graft.

- **Format last, then commit (#81).** Any edit to a prettier-formatted file (`README.md`, `AGENTS.md`) after a fmt pass reintroduces the lint failure — it only surfaces upstream after graft/push, because the sandbox check ran before the edit. So for any change touching formatted files, `trunk fmt --all` is the **last** step before committing: no docs edits after it. (During #76 adoption the gates section was added to this file after the last fmt pass; upstream lint failed on exactly that — the RWX gate that caught it is gone, so the fmt pass is the only guard now.)

Subtree sync loop (`.rwx/` deleted everywhere, so there is no standalone-variant divergence anymore; the graft below is the whole loop):

1. `scripts/subtree.sh push mojo-csv2vortex` fast-forwards when possible. If a push rejects non-fast-forward, graft instead: `git commit-tree <HEAD:packages/mojo-csv2vortex-tree> -p <upstream-main>`, push that ref. (No standalone-variant file to restore anymore — `.rwx/` is gone on both sides.)
