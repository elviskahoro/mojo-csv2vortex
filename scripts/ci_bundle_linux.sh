#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/ci_cd_root.sh"
bash scripts/prepare_portable_bundle.sh
tar -czf /tmp/csv2vortex-linux-x86_64.tar.gz bundle/build bundle/lib run-vex.sh run-vortex-csv.sh run-csv2vortex.sh
echo "== bundle contents (must contain no Python/pixi) ==="
tar -tzf /tmp/csv2vortex-linux-x86_64.tar.gz
if tar -tzf /tmp/csv2vortex-linux-x86_64.tar.gz | grep -qiE "libpython|site-packages|\.pixi/|python[0-9.]+/"; then
	echo "error: Python/pixi payload in bundle" >&2; exit 1
fi
ls -lh /tmp/csv2vortex-linux-x86_64.tar.gz
