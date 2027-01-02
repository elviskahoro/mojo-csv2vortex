# CI: Depot + CircleCI (parallel)

The native `vex` gate uses **shared scripts** under `scripts/ci_*.sh` so Depot, CircleCI, and RWX run the same commands.

| System       | What runs                                      | macOS bundle         |
| ------------ | ---------------------------------------------- | -------------------- |
| **Depot**    | `fast`, `roundtrip` (Linux), `roundtrip-macos` | yes (artifact)       |
| **CircleCI** | `vex-fast`, `vex-roundtrip-linux`              | no (use Depot macOS) |
| **RWX**      | `test` + `quixote-roundtrip`                   | no                   |

## Triggers (simultaneously)

1. **Push / PR** to `main` with changes under `packages/mojo-csv2vortex/`

   - **CircleCI**: path-filtering setup (`.circleci/config.yml`) starts the continuation workflow (`.circleci/continue_config.yml`).
   - **Depot**: workflow `csv2vortex-ci` (`packages/mojo-csv2vortex/.depot/workflows/ci.yml` or monorepo `.depot/workflows/csv2vortex-ci.yml`) on `push` / `pull_request`.

2. **Optional**: set `DEPOT_TOKEN` in CircleCI project env; job `depot-trigger` also runs `depot ci run --job roundtrip --job roundtrip-macos` so Depot starts in the same pipeline as CircleCI even without a separate GitHub hook.

## Manual

```bash
# Depot (from monorepo root)
depot ci run --workflow .depot/workflows/csv2vortex-ci.yml -f
depot ci run --workflow .depot/workflows/csv2vortex-ci.yml --job roundtrip-macos -f

# CircleCI
# Re-run from UI after enabling project on github.com/elviskahoro/mojo-monorepo
```
