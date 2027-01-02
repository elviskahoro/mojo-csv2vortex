#!/usr/bin/env bash
# Build libvex_bridge (Arrow CSV + Quixote Vortex). Requires build_quixote_vortex.sh first.
set -euo pipefail
ROOT="$(cd "$(dirname "${0}")/.." && pwd)"
SDK="${ROOT}/build/quixote-sdk"
QUIXOTE_SRC="${ROOT}/build/quixote-vortex/quixote"
NATIVE_BUILD="${ROOT}/build/native"

[[ -f "${SDK}/lib/cmake/Quixote/QuixoteConfig.cmake" ]] || {
	echo "error: missing Quixote SDK at ${SDK}; run scripts/build_quixote_vortex.sh first" >&2
	exit 1
}

PIXIPY="$(pixi run python -c 'import sys; print(sys.executable)')"
ARROW_DIR="$("${PIXIPY}" -c 'import sys; print(sys.prefix + "/lib/cmake/Arrow")')"
PYARROW_LIB="$(pixi run python -c 'import pyarrow as pa; pa.create_library_symlinks(); print(pa.get_library_dirs()[0])')"

cmake -S "${ROOT}/native" -B "${NATIVE_BUILD}" -G Ninja \
	-DCMAKE_BUILD_TYPE=RelWithDebInfo \
	-DCMAKE_PREFIX_PATH="${SDK}" \
	-DArrow_DIR="${ARROW_DIR}" \
	-DPython_EXECUTABLE="${PIXIPY}" \
	-DVEX_BRIDGE_RPATH="${PYARROW_LIB}"

cmake --build "${NATIVE_BUILD}"

OUT="${NATIVE_BUILD}/libvex_bridge"
case "$(uname -s)" in
Darwin) OUT="${OUT}.dylib" ;;
Linux) OUT="${OUT}.so" ;;
*)
	echo "unsupported OS" >&2
	exit 1
	;;
esac

mkdir -p "${ROOT}/build"
cp -f "${OUT}" "${ROOT}/build/"
echo "built: build/$(basename "${OUT}")"
