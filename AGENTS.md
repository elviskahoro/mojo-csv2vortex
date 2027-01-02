# Agent instructions — mojo-csv2vortex

CSV-to-Vortex converter: Mojo CLI + native libvex_bridge (Arrow C++ CSV + Quixote Vortex). No Python at runtime. Tracks elviskahoro/mojo-monorepo#61.

## Never build locally — RWX sandbox always

Never run builds, tests, or `mojo`/`pixi` locally. Every build/test/format runs in the RWX sandbox (`.rwx/sandbox.yml`, clones this repo) or as an RWX pipeline run. Local runs diverge from CI (Linux, pinned toolchain).

```bash
rwx sandbox exec -- pixi run test
rwx sandbox exec -- pixi run build
rwx sandbox stop   # when done
```

Auth: `rwx whoami` must show Organization: elviskahoro. Tokens arrive as `RWX_ACCESS_TOKEN_<SUFFIX>`; export the matching one as `RWX_ACCESS_TOKEN` (never print values). If none matches, report the blocker — never fall back to local builds or another workspace.

## Layout

- `cmd/csv2vortex/main.mojo` — CLI: overwrite check, temp path, atomic publish.
- `src/cli.mojo` — pure arg parsing (unit-tested, no I/O).
- `src/bridge.mojo` — `dlopen` `libvex_bridge`, call `vex_convert_csv`. (The old `src/convert.mojo` Python bridge is deleted; the binary links no Python.)
- `python/csv2vortex/convert.py` — PyArrow CSV read + Quixote `sink_vortex` write + `scan_vortex` read-back verification.
- `scripts/build_quixote_vortex.sh` — pinned source build of Quixote with Vortex 0.93.0 / Rust 1.99.1. Heavy; run on RWX Linux, not a laptop loop. Builds with `-DQUIXOTE_DEVELOPER_MODE=OFF` (the `dev` preset otherwise requires ccache + mold + 50 GiB free for its workspace check).
- `.rwx/ci.yml` — fast suite + heavy `quixote-roundtrip` task (this build, round-trip test enabled, CLI end-to-end). Standalone-repo clone layout like mojo-kson; reaches upstream via `scripts/subtree.sh push`.

## Gotchas

- Standard Quixote wheels omit Vortex. If `scan_vortex` raises NotImplementedError ("built without Vortex support"), the wrong wheel is loaded — check `qe.__file__`, then rebuild via the script.
- Quixote has no CSV scan; PyArrow owns CSV parsing. Do not add a C++ FFI path without re-deciding the integration question in issue #61.
- The Mojo binary links no Python (no `std.python` import anywhere under `src/`/`cmd/`): it runs bare outside pixi as long as `libvex_bridge` and its Arrow/Quixote libs resolve (rpath or `DYLD_LIBRARY_PATH`/`LD_LIBRARY_PATH`, `VEX_BRIDGE_LIB` override). `pixi run vex ...` (`vortex-csv`/`csv2vortex` aliases) is only a convenience wrapper. The `python/` package remains a test/CI reference only.
- Format Mojo with `mojo format -l 88` (`pixi run format`), in the sandbox.

## Lint / type-check gates (scaffold-mojo adoption, #76)

Standard monorepo setup via `scripts/scaffold-mojo/` (canonical prompt at monorepo root `scripts/scaffold-mojo/prompt.md`):

- `.trunk/trunk.yaml` — mojo-check (entry points `tests/test_*.mojo:cmd/*/main.mojo`, package alias `csv2vortex=${workspace}/src` as in `scripts/build.sh`), ruff, tach, and the oss-linter-trunk baseline set. `merge.required_statuses`: `RWX: lint`, `RWX: tach-external` (posted by `.rwx/trunk-check.yml`).
- `.rwx/mojo-check.yml` — blocking Mojo type-check; `.rwx/trunk-check.yml` — full Trunk lint + tach-external task; `.rwx/pyrefly.yml` — manual synced-venv pyrefly (`rwx run .rwx/pyrefly.yml --wait`). No kernel-browser pipeline: this package has no browser tests.
- `pyproject.toml` + `uv.lock` at the package **root** — the uv lint project (pyarrow runtime dep; dev group pins `pyrefly==1.3.1`, `pyright==1.1.414`, `tach==0.35.3`, matching `.trunk/trunk.yaml` — bump both sides together; `[tool.uv] exclude-newer` is a deliberate cooldown). Root placement is load-bearing: a `pyproject.toml` in `python/` makes tach treat that subdir as a separate project and drop its imports as non-first-party. Runtime stays pixi (`pixi.toml`); this project only syncs the lint venv. Quixote is deliberately not a uv dep (source-built with Vortex into the pixi env) — pyrefly warns on its lazy import (`missing-import = "warn"`), tach excludes it under `[external]`.
- `tach.toml` at the root — strict default-deny graph: `csv2vortex` (core, external `pyarrow`) and `python.test_convert` (entrypoints, depends on `csv2vortex`; interface exposes `convert_csv`). tach only sees top-level imports, so the test imports `convert_csv` at module level (safe: `convert.py` imports quixote lazily). Run from the package root: `uv run --frozen tach check`.
- `ruff.toml` at the root — select ALL with curated ignores; per-file carve-outs for `tests/**` and for `convert.py`'s user-facing `ValueError` messages / lazy quixote import (see comments there).

`rwx run` of the generated pipelines clones the standalone upstream repo, so verify pre-push in the sandbox (monorepo clone) and let the pipelines run for real on upstream after `scripts/subtree.sh push mojo-csv2vortex`.

- **Format last, then commit (#81).** Any edit to a prettier-formatted file (`README.md`, `AGENTS.md`) after a fmt pass reintroduces the lint failure — it only surfaces upstream after graft/push, because the sandbox check ran before the edit. So for any change touching formatted files, `rwx sandbox exec -- trunk fmt --all` followed by `rwx sandbox exec -- trunk check --all` is the **last** step before committing: no docs edits after it. (During #76 adoption the gates section was added to this file after the last fmt pass; upstream `RWX: lint` failed on exactly that, fixed by re-running fmt in the sandbox and recommitting.)

Subtree sync loop (upstream `.rwx/sandbox.yml` is a standalone variant — clones the standalone repo, exec at root — while the subtree copy clones the monorepo; this one-file divergence is permanent, sibling pattern e.g. mojo-kson):

1. After a push, restore the standalone variant upstream (one commit touching only `.rwx/sandbox.yml`).
2. Before the next `subtree.sh push`, merge upstream back into the monorepo with `git merge -X subtree=packages/mojo-csv2vortex <upstream-main>` and restore the monorepo variant of `.rwx/sandbox.yml` in a follow-up commit (tree must end unchanged vs pre-merge).
3. `scripts/subtree.sh push mojo-csv2vortex` then fast-forwards (verified 2027-01-01: plain `git subtree split` tip is a descendant of upstream main, differing only in `sandbox.yml`). If a push ever rejects non-fast-forward again, graft instead: `git commit-tree <HEAD:packages/mojo-csv2vortex-tree> -p <upstream-main>`, push that ref, then restore the standalone `sandbox.yml` upstream.
