#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/ci_cd_root.sh"
# shellcheck source=scripts/ci_install_pixi.sh
source "${SCRIPT_DIR}/ci_install_pixi.sh"
pixi install --locked
pixi run test
