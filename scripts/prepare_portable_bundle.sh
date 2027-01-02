#!/usr/bin/env bash
# Copy native libs and wire run-vex.sh to the Mojo binary (no Python at runtime).
set -euo pipefail
cd "$(dirname "$0")/.."

[[ -f build/csv2vortex-bin ]] || {
	echo "error: run pixi run build first" >&2
	exit 1
}
[[ -f build/libvex_bridge.dylib || -f build/libvex_bridge.so ]] || {
	echo "error: missing libvex_bridge; run build_native_bridge.sh" >&2
	exit 1
}

PYARROW_LIB="$(pixi run python -c 'import pyarrow as pa; pa.create_library_symlinks(); print(pa.get_library_dirs()[0])')"
mkdir -p bundle/lib
cp -f build/libvex_bridge.* bundle/lib/ 2>/dev/null || cp -f build/libvex_bridge.so bundle/lib/

# libarrow lives either in the pyarrow package dir (symlinks from
# create_library_symlinks) or in the pixi prefix lib/ (conda pyarrow,
# versioned name like libarrow.2600.1.0.dylib). Resolve whichever exists
# and copy the real file under its real basename, matching the install
# name libvex_bridge was linked against.
LIBDIR="${PYARROW_LIB}"
case "$(uname -s)" in
Darwin) pattern='libarrow*.dylib' ;;
*) pattern='libarrow.so*' ;;
esac
# shellcheck disable=SC2086
if ! ls "${LIBDIR}"/${pattern} >/dev/null 2>&1; then
	LIBDIR="$(pixi run python -c 'import sys; print(sys.prefix + "/lib")')"
fi
# Copy ONLY the libarrow libvex_bridge actually links (by install name).
# A glob copies libarrow_python/flight/acero variants too — bloat, and
# libarrow_python itself links CPython.
BRIDGE="build/libvex_bridge.dylib"
[[ -f "${BRIDGE}" ]] || BRIDGE="build/libvex_bridge.so"
if [[ "$(uname -s)" == Darwin ]]; then
	NEED="$(otool -L "${BRIDGE}" | awk 'NR>1 {print $1}' | grep -i libarrow | head -1 | xargs basename)"
else
	NEED="$(ldd "${BRIDGE}" | awk '/libarrow/ {print $3}' | head -1 | xargs -r basename)"
fi
if [[ -n "${NEED}" && -f "${LIBDIR}/${NEED}" ]]; then
	cp -fL "${LIBDIR}/${NEED}" "bundle/lib/${NEED}"
else
	for src in "${LIBDIR}"/libarrow.[0-9]*; do
		[[ -f "${src}" ]] || continue
		cp -fL "${src}" "bundle/lib/$(basename "${src}")"
		break
	done
fi

# Ship stripped copies only: the tarball is the Mojo binary + native libs
# (libvex_bridge, libarrow, Quixote/Vortex FFI) — no CPython, no pixi env,
# no site-packages. Stripping keeps it well under the ~200MB a bundled
# Python tree would add.
mkdir -p bundle/build
cp -f build/csv2vortex-bin bundle/build/csv2vortex-bin
for f in bundle/build/csv2vortex-bin bundle/lib/libvex_bridge.* bundle/lib/libarrow.*; do
	[[ -f "${f}" ]] && strip "${f}" 2>/dev/null || true
done

# Fail the bundle if anything linked into it needs Python.
for f in bundle/build/csv2vortex-bin bundle/lib/libvex_bridge.*; do
	case "$(uname -s)" in
	Darwin) deps="$(otool -L "${f}" 2>/dev/null || true)" ;;
	*) deps="$(ldd "${f}" 2>/dev/null || true)" ;;
	esac
	if printf '%s' "${deps}" | grep -qi 'python'; then
		echo "error: ${f} links Python: ${deps}" >&2
		exit 1
	fi
done

cat >run-vex.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DYLD_LIBRARY_PATH="${ROOT}/bundle/lib:${DYLD_LIBRARY_PATH-}"
export LD_LIBRARY_PATH="${ROOT}/bundle/lib:${LD_LIBRARY_PATH-}"
exec "${ROOT}/build/csv2vortex-bin" "$@"
EOF
chmod +x run-vex.sh
ln -sf run-vex.sh run-vortex-csv.sh
ln -sf run-vex.sh run-csv2vortex.sh
echo "native portable bundle ready: ./run-vex.sh <in.csv> [-o out.vortex]"
