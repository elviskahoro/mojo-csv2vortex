#!/usr/bin/env bash
# Native vex gate: Quixote+Vortex, libvex_bridge, tests, CLI end-to-end.
set -euo pipefail
# Absolute script dir: ci_cd_root.sh cd's to the package root, after which
# a relative "$(dirname "$0")" (monorepo layout: packages/.../scripts)
# no longer resolves.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/ci_cd_root.sh"
# shellcheck source=scripts/ci_install_pixi.sh
source "${SCRIPT_DIR}/ci_install_pixi.sh"
# shellcheck source=scripts/ci_install_heavy_tools.sh
source "${SCRIPT_DIR}/ci_install_heavy_tools.sh"

pixi install --locked
bash scripts/build_quixote_vortex.sh
bash scripts/build_native_bridge.sh
QUIXOTE_TEST_VORTEX=1 pixi run test
pixi run build
pixi run vex tests/sample.csv -o /tmp/sample.vortex
pixi run python -c 'import quixote as qe; t = qe.scan_vortex("/tmp/sample.vortex").to_arrow(); assert t.num_rows == 4, t.num_rows; assert [f.name for f in t.schema] == ["region", "amount", "active", "day"]; print("round-trip ok:", t.num_rows, "rows")'
# Existing output is always replaced (verified temp-then-rename), no flag needed.
pixi run vex tests/sample.csv -o /tmp/sample.vortex
pixi run vex --overwrite tests/sample.csv -o /tmp/sample.vortex
