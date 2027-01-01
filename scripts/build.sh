#!/usr/bin/env bash
# Build the csv2vortex binary: mojo build -I build -I . cmd/csv2vortex/main.mojo
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
ln -sfn ../src build/csv2vortex
mojo build -I build -I . cmd/csv2vortex/main.mojo -o build/csv2vortex-bin
echo "built: build/csv2vortex-bin"
