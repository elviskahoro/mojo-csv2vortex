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

case "$(uname -s)" in
Darwin)
	cp -f "${PYARROW_LIB}/libarrow."*".dylib" bundle/lib/ 2>/dev/null || cp -f "${PYARROW_LIB}/libarrow.dylib" bundle/lib/
	;;
Linux)
	cp -f "${PYARROW_LIB}/libarrow.so"* bundle/lib/
	;;
esac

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