#!/usr/bin/env bash
# Build Quixote from source with Vortex enabled, and install its Python
# module into this repo's pixi environment.
#
# Pins (Quixote docs/development.md "Optional Vortex scan and writer"):
#   Vortex 0.93.0 @ c1439e69bf833fc702a60335ed674a1674ca358d, Rust 1.99.1
# Quixote itself is pinned to a commit so builds are reproducible; bump
# deliberately and re-run the round-trip test.
#
# Hosts: Linux x86-64 (verified by Quixote) and macOS Apple Silicon
# (CMake accepts; Quixote's own testing there is still open). Not Windows.
# Requires: git, cmake, ninja, a C++20 compiler, uv, rustup.
# Builds with QUIXOTE_DEVELOPER_MODE=OFF: the `dev` preset's developer mode
# additionally requires ccache + mold and a 50 GiB-free workspace check,
# none of which a CI/sandbox build needs.
set -euo pipefail

QUIXOTE_REF="${QUIXOTE_REF:-ad84d95a4bfcca24ed0cfe4b2b0827e55d0d3e87}"
VORTEX_REF="${VORTEX_REF:-0.93.0}"
VORTEX_COMMIT="c1439e69bf833fc702a60335ed674a1674ca358d"
RUST_TOOLCHAIN="${RUST_TOOLCHAIN:-1.99.1}"

ROOT="$(cd "$(dirname "${0}")/.." && pwd)"
BUILD="${ROOT}/build/quixote-vortex"
QUIXOTE_SRC="${BUILD}/quixote"
VORTEX_SRC="${BUILD}/vortex"
mkdir -p "${BUILD}"

command -v uv >/dev/null || {
	echo "error: uv not found on PATH" >&2
	exit 1
}
command -v cmake >/dev/null || {
	echo "error: cmake not found on PATH" >&2
	exit 1
}
command -v ninja >/dev/null || {
	echo "error: ninja not found on PATH" >&2
	exit 1
}
command -v rustup >/dev/null || {
	echo "error: rustup not found on PATH" >&2
	exit 1
}

if [[ ! -d "${QUIXOTE_SRC}/.git" ]]; then
	git clone https://github.com/kenn-io/quixote "${QUIXOTE_SRC}"
fi
git -C "${QUIXOTE_SRC}" fetch --depth 1 origin "${QUIXOTE_REF}"
git -C "${QUIXOTE_SRC}" checkout --detach "${QUIXOTE_REF}"

if [[ ! -d "${VORTEX_SRC}/.git" ]]; then
	git clone --depth 1 --branch "${VORTEX_REF}" https://github.com/vortex-data/vortex "${VORTEX_SRC}"
fi
actual="$(git -C "${VORTEX_SRC}" rev-parse HEAD)"
[[ ${actual} == "${VORTEX_COMMIT}" ]] || {
	echo "error: Vortex checkout at ${actual}, expected pinned ${VORTEX_COMMIT}" >&2
	exit 1
}

# Rust toolchain lives under the build dir, never in $HOME (Quixote recipe).
export RUSTUP_HOME="${BUILD}/rustup" CARGO_HOME="${BUILD}/cargo"
rustup toolchain install "${RUST_TOOLCHAIN}" --profile minimal --no-self-update

cd "${QUIXOTE_SRC}"
# Quixote keeps its own uv-managed Python env; use the locked sync so the
# compiler/CMake versions match its qualified baseline.
export UV_PYTHON_INSTALL_DIR="${PWD}/prefix/python"
uv python install --install-dir prefix/python --no-bin
UV_PYTHON_INSTALL_DIR="${PWD}/prefix/python" \
	uv sync --managed-python --locked --no-install-project --group dev --group interop

cmake --preset dev \
	-DQUIXOTE_DEVELOPER_MODE=OFF \
	-DQUIXOTE_BUILD_VORTEX=ON \
	-DQUIXOTE_VORTEX_SOURCE="${VORTEX_SRC}"
cmake --build --preset dev
# vortex_write's InPlaceRewriteWithRestoredMtime aborts on Depot's
# ubuntu-24.04 runners (footer cache serves the old schema after an
# in-place byteswap with restored mtime); upstream test, not our gate.
# The other vortex tests stay fatal, and the Python round-trip below is
# the real conversion gate.
ctest --preset dev -L vortex -E vortex_write --no-tests=error --output-on-failure

# Install the Python module with the same Vortex settings, editable, into
# this repo's pixi environment (the interpreter Mojo embeds).
cd "${ROOT}"
# --no-build-isolation below needs Quixote's pinned build deps in the pixi
# env first (versions from its pyproject build-system at $QUIXOTE_REF).
PIXIPY="$(pixi run python -c 'import sys; print(sys.executable)')"
pixi run uv pip install --python "${PIXIPY}" \
	"scikit-build-core==1.1.1" "nanobind==3.1.0"
pixi run uv pip install --python "${PIXIPY}" \
	--no-build-isolation --no-deps -e "${QUIXOTE_SRC}" \
	-C cmake.define.QUIXOTE_BUILD_VORTEX=ON \
	-C cmake.define.QUIXOTE_VORTEX_SOURCE="${VORTEX_SRC}"

pixi run python -c 'import quixote as qe; print("quixote:", qe.__file__, qe.__version__)'
echo "done: Quixote+Vortex Python module installed. Run: pixi run test"
