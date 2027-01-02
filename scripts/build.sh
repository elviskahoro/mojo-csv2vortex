#!/usr/bin/env bash
# Build libvex_bridge (when SDK exists) and the vex Mojo binary.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
ln -sfn ../src build/csv2vortex

if [[ -f build/quixote-sdk/lib/cmake/Quixote/QuixoteConfig.cmake ]]; then
	bash scripts/build_native_bridge.sh
fi

mojo build -I build -I . cmd/csv2vortex/main.mojo -o build/csv2vortex-bin
echo "built: build/csv2vortex-bin"
