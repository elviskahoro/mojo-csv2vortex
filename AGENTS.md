# Agent instructions — mojo-csv2vortex

CSV-to-Vortex converter in Mojo via Quixote (Python interop). Tracks
elviskahoro/mojo-monorepo#61.

## Never build locally — RWX sandbox always

Never run builds, tests, or `mojo`/`pixi` locally. Every build/test/format
runs in the RWX sandbox (`.rwx/sandbox.yml`, clones this repo) or as an RWX
pipeline run. Local runs diverge from CI (Linux, pinned toolchain).

```bash
rwx sandbox exec -- pixi run test
rwx sandbox exec -- pixi run build
rwx sandbox stop   # when done
```

Auth: `rwx whoami` must show Organization: elviskahoro. Tokens arrive as
`RWX_ACCESS_TOKEN_<SUFFIX>`; export the matching one as `RWX_ACCESS_TOKEN`
(never print values). If none matches, report the blocker — never fall
back to local builds or another workspace.

## Layout

- `cmd/csv2vortex/main.mojo` — CLI: overwrite check, temp path, atomic publish.
- `src/cli.mojo` — pure arg parsing (unit-tested, no I/O).
- `src/convert.mojo` — Mojo -> Python bridge (`std.python.Python`).
- `python/csv2vortex/convert.py` — PyArrow CSV read + Quixote `sink_vortex`
  write + `scan_vortex` read-back verification.
- `scripts/build_quixote_vortex.sh` — pinned source build of Quixote with
  Vortex 0.93.0 / Rust 1.99.1. Heavy; run on RWX Linux, not a laptop loop.
  Builds with `-DQUIXOTE_DEVELOPER_MODE=OFF` (the `dev` preset otherwise
  requires ccache + mold + 50 GiB free for its workspace check).
- `.rwx/ci.yml` — fast suite + heavy `quixote-roundtrip` task (this build,
  round-trip test enabled, CLI end-to-end). Standalone-repo clone layout
  like mojo-kson; reaches upstream via `scripts/subtree.sh push`.

## Gotchas

- Standard Quixote wheels omit Vortex. If `scan_vortex` raises
  NotImplementedError ("built without Vortex support"), the wrong wheel is
  loaded — check `qe.__file__`, then rebuild via the script.
- Quixote has no CSV scan; PyArrow owns CSV parsing. Do not add a C++ FFI
  path without re-deciding the integration question in issue #61.
- The Mojo binary embeds the pixi environment's Python: the Quixote module
  must be installed into that same environment (the build script does).
  Run the binary via `pixi run csv2vortex ...`; bare execution outside the
  pixi env crashes (`PyRun_SimpleString` not found).
- Format Mojo with `mojo format -l 88` (`pixi run format`), in the sandbox.
- Roborev (`rwx run .rwx/roborev.yml --wait`) must be dispatched from a
  standalone clone, not the monorepo subtree: `init.ref` is the local HEAD
  sha, which the pipeline clones from the standalone repo, and a monorepo
  sha does not exist there. To review a delta that already landed on
  standalone `main`, push a throwaway probe commit (tree = main's tree,
  parent = the last reviewed base) as a branch, dispatch from a clone of
  it, then delete the branch (#77).
