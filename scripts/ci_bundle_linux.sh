#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/ci_cd_root.sh"
bash scripts/prepare_portable_bundle.sh
tar -czf /tmp/csv2vortex-linux-x86_64.tar.gz build/csv2vortex-bin bundle/lib run-vex.sh run-vortex-csv.sh run-csv2vortex.sh
ls -lh /tmp/csv2vortex-linux-x86_64.tar.gz