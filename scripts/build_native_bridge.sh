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
PREFIX_LIB="$(pixi run python -c 'import sys; print(sys.prefix + "/lib")')"
PYARROW_LIBS_DIR="$(pixi run python -c 'import os, pyarrow; print(os.path.join(os.path.dirname(os.path.dirname(pyarrow.__file__)), "pyarrow.libs"))')"
# libarrow's home varies by platform/packaging: conda prefix lib/
# (Linux: pyarrow's own lib dir lacks the soname file, so dlopen failed
# "libarrow.so.2600: cannot open shared object"), pyarrow's lib dir with
# create_library_symlinks() symlinks (macOS), or vendored pyarrow.libs/.
# Point the bridge rpath at the first candidate actually containing
# libarrow; warn and keep the old default if none does (never hard-fail:
# the pre-fix behavior worked on macOS).
ARROW_LIB_DIR=""
for cand in "${PREFIX_LIB}" "${PYARROW_LIB}" "${PYARROW_LIBS_DIR}"; do
	if ls "${cand}"/libarrow.* >/dev/null 2>&1; then
		ARROW_LIB_DIR="${cand}"
		break
	fi
done
if [[ -z ${ARROW_LIB_DIR} ]]; then
	echo "warn: no libarrow in ${PREFIX_LIB}, ${PYARROW_LIB}, or ${PYARROW_LIBS_DIR}; falling back to pyarrow lib dir" >&2
	ARROW_LIB_DIR="${PYARROW_LIB}"
fi
echo "bridge rpath libarrow dir: ${ARROW_LIB_DIR}"

cmake -S "${ROOT}/native" -B "${NATIVE_BUILD}" -G Ninja \
	-DCMAKE_BUILD_TYPE=RelWithDebInfo \
	-DCMAKE_PREFIX_PATH="${SDK}" \
	-DArrow_DIR="${ARROW_DIR}" \
	-DPython_EXECUTABLE="${PIXIPY}" \
	-DVEX_BRIDGE_RPATH="${ARROW_LIB_DIR}"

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
