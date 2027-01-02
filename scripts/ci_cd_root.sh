#!/usr/bin/env bash
# Resolve package root (standalone clone or monorepo subtree).
set -euo pipefail
PKG_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -f "${PKG_ROOT}/pixi.toml" ]]; then
	cd "${PKG_ROOT}"
elif [[ -f "${PKG_ROOT}/packages/mojo-csv2vortex/pixi.toml" ]]; then
	cd "${PKG_ROOT}/packages/mojo-csv2vortex"
else
	echo "error: cannot find packages/mojo-csv2vortex/pixi.toml" >&2
	exit 1
fi
