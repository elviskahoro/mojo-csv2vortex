#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/ci_cd_root.sh"
# shellcheck source=scripts/ci_install_pixi.sh
source "$(dirname "$0")/ci_install_pixi.sh"
pixi install --locked
pixi run test
