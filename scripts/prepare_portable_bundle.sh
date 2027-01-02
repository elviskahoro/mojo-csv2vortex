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
# Copy ONLY the libarrow libvex_bridge actually links (by install name).
# A glob copies libarrow_python/flight/acero variants too — bloat, and
# libarrow_python itself links CPython. The needed file may live in the
# pyarrow package dir or in the pixi prefix lib/ (conda pyarrow) — the
# pyarrow dir also contains libarrow_python*.dylib, so existence of
# libarrow* there is NOT proof the needed file is there: search both.
BRIDGE="build/libvex_bridge.dylib"
[[ -f ${BRIDGE} ]] || BRIDGE="build/libvex_bridge.so"
if [[ "$(uname -s)" == Darwin ]]; then
	NEED="$(otool -L "${BRIDGE}" | awk 'NR>1 {print $1}' | grep -i libarrow | head -1 | xargs basename)"
else
	NEED="$(ldd "${BRIDGE}" | awk '/libarrow/ {print $3}' | head -1 | xargs -r basename)"
fi
PREFIX_LIB="$(pixi run python -c 'import sys; print(sys.prefix + "/lib")')"
FOUND=""
for dir in "${PYARROW_LIB}" "${PREFIX_LIB}"; do
	if [[ -n ${NEED} && -f "${dir}/${NEED}" ]]; then
		FOUND="${dir}/${NEED}"
		break
	fi
done
if [[ -z ${FOUND} ]]; then
	for dir in "${PREFIX_LIB}" "${PYARROW_LIB}"; do
		for src in "${dir}"/libarrow.[0-9]*; do
			[[ -f ${src} ]] || continue
			FOUND="${src}"
			break 2
		done
	done
fi
[[ -n ${FOUND} ]] || {
	echo "error: libarrow not found (needed: ${NEED:-unknown}) in ${PYARROW_LIB} or ${PREFIX_LIB}" >&2
	exit 1
}
cp -fL "${FOUND}" "bundle/lib/$(basename "${FOUND}")"
echo "bundle libarrow: ${FOUND} -> bundle/lib/$(basename "${FOUND}")"

# Ship stripped copies only: the tarball is the Mojo binary + native libs
# (libvex_bridge, libarrow, Quixote/Vortex FFI) — no CPython, no pixi env,
# no site-packages. Stripping keeps it well under the ~200MB a bundled
# Python tree would add.
mkdir -p bundle/build
cp -f build/csv2vortex-bin bundle/build/csv2vortex-bin
for f in bundle/build/csv2vortex-bin bundle/lib/libvex_bridge.* bundle/lib/libarrow.*; do
	[[ -f ${f} ]] && strip "${f}" 2>/dev/null || true
done
# Stripping arm64 binaries removes the signature; a stock macOS kills
# unsigned arm64 code with SIGKILL. Re-sign ad-hoc after stripping.
if [[ "$(uname -s)" == Darwin ]]; then
	for f in bundle/build/csv2vortex-bin bundle/lib/*; do
		[[ -f ${f} ]] && codesign -s - -f "${f}" 2>/dev/null || true
	done
fi

# Copy every remaining @rpath dependency of the binary and shipped libs,
# transitively (libKGENCompilerRTShared itself needs
# libAsyncRTRuntimeGlobals.so), from the pixi prefix lib. Without these
# the bundle only runs where a pixi env happens to sit at the build-time
# absolute rpath — the Depot smoke test passed spuriously that way; a
# bare local run aborts in dyld. Iterate to a fixpoint, then assert
# closure: every @rpath dep of every shipped file is in bundle/lib
# (system deps under /usr/lib and /System are exempt).
rpath_deps() {
	if [[ "$(uname -s)" == Darwin ]]; then
		otool -L "$1" 2>/dev/null | awk 'NR>1 {print $1}' | grep '^@rpath/' || true
	else
		# ldd never prints @rpath on Linux: emit prefix-lib deps only —
		# resolved paths under PREFIX_LIB, plus "not found" sonames that
		# exist there. Without this the closure loop copies nothing on
		# Linux and the bare bundle dies on transitive deps (e.g.
		# libarrow's azure storage libs). Scoping keeps the closure
		# assert below meaningful (system libs are exempt).
		ldd "$1" 2>/dev/null | awk '$2 == "=>" { if ($3 == "not" && $4 == "found") print $1; else print $3 }' | while read -r dep; do
			case "${dep}" in
			"${PREFIX_LIB}/"*) echo "${dep}" ;;
			*) [[ -f "${PREFIX_LIB}/${dep}" ]] && echo "${PREFIX_LIB}/${dep}" ;;
			esac
		done
	fi
}
for _ in 1 2 3 4 5 6 7 8; do
	copied=0
	for dep_B in bundle/build/csv2vortex-bin bundle/lib/*; do
		[[ -f ${dep_B} ]] || continue
		for dep in $(rpath_deps "${dep_B}"); do
			base="$(basename "${dep}")"
			if [[ ! -f "bundle/lib/${base}" && -f "${PREFIX_LIB}/${base}" ]]; then
				cp -fL "${PREFIX_LIB}/${base}" "bundle/lib/${base}"
				strip "bundle/lib/${base}" 2>/dev/null || true
				if [[ "$(uname -s)" == Darwin ]]; then
					codesign -s - -f "bundle/lib/${base}" 2>/dev/null || true
				fi
				echo "bundle rpath dep: ${PREFIX_LIB}/${base} -> bundle/lib/${base}"
				copied=1
			fi
		done
	done
	[[ ${copied} == 0 ]] && break
done
for dep_B in bundle/build/csv2vortex-bin bundle/lib/*; do
	[[ -f ${dep_B} ]] || continue
	for dep in $(rpath_deps "${dep_B}"); do
		base="$(basename "${dep}")"
		[[ -f "bundle/lib/${base}" ]] || {
			echo "error: ${dep_B} needs ${base} but it is not in bundle/lib" >&2
			exit 1
		}
	done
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
# Tarball layout: bundle/build/<bin> + bundle/lib; dev layout: build/<bin>.
if [[ -x "${ROOT}/bundle/build/csv2vortex-bin" ]]; then
	exec "${ROOT}/bundle/build/csv2vortex-bin" "$@"
else
	exec "${ROOT}/build/csv2vortex-bin" "$@"
fi
EOF
chmod +x run-vex.sh
ln -sf run-vex.sh run-vortex-csv.sh
ln -sf run-vex.sh run-csv2vortex.sh
echo "native portable bundle ready: ./run-vex.sh <in.csv> [-o out.vortex]"
