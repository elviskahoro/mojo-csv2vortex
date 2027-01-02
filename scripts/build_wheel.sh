#!/usr/bin/env bash
# Build the PyPI wheel (mojo-python-extensions skill, malloy shape):
# stage the portable bundle (scripts/prepare_portable_bundle.sh output)
# into pypkg/csv2vortex/_binary/ and build a platform wheel with
# setuptools. Needs: bundle/ from a completed native build, and a
# python with setuptools+wheel (set PYTHON=... or install them).
set -euo pipefail
source "$(dirname "$0")/ci_cd_root.sh"

PYTHON="${PYTHON:-python3}"
"${PYTHON}" -c 'import build' 2>/dev/null || {
	echo "error: ${PYTHON} lacks the build frontend; set PYTHON to an env with it (pip install build)" >&2
	exit 1
}

[[ -f bundle/build/csv2vortex-bin && -d bundle/lib ]] || {
	echo "error: missing bundle/; run scripts/build.sh, build_native_bridge.sh, then prepare_portable_bundle.sh" >&2
	exit 1
}
compgen -G 'bundle/lib/libvex_bridge.*' >/dev/null || {
	echo "error: bundle/lib has no libvex_bridge" >&2
	exit 1
}

# Version must agree across pixi.toml, root pyproject.toml, pypkg/pyproject.toml.
pkg_version="$(sed -n 's/^version = "\(.*\)"/\1/p' pixi.toml | head -1)"
wheel_version="$(sed -n 's/^version = "\(.*\)"/\1/p' pypkg/pyproject.toml | head -1)"
[[ ${pkg_version} == "${wheel_version}" ]] || {
	echo "error: version mismatch pixi.toml=${pkg_version} pypkg/pyproject.toml=${wheel_version}" >&2
	exit 1
}

case "$(uname -s)-$(uname -m)" in
Darwin-arm64) plat_name="macosx_11_0_arm64" ;;
Linux-x86_64) plat_name="manylinux_2_28_x86_64" ;;
*)
	echo "error: unsupported build platform $(uname -s)-$(uname -m)" >&2
	exit 1
	;;
esac

stage="pypkg/csv2vortex/_binary"
rm -rf "${stage}/bin" "${stage}/lib"
mkdir -p "${stage}/bin" "${stage}/lib"
cp -f bundle/build/csv2vortex-bin "${stage}/bin/csv2vortex-bin"
cp -f bundle/lib/* "${stage}/lib/"
chmod +x "${stage}/bin/csv2vortex-bin"
find "${stage}" -type f -exec ls -lh {} +

# Plat tag via a generated setup.cfg (setuptools merges it with the
# pyproject [tool.distutils.bdist_wheel] python-tag); removed on exit so
# the tree stays clean. `python -m build` replaces direct setup.py calls.
trap 'rm -f pypkg/setup.cfg' EXIT
printf '[bdist_wheel]\nplat-name = %s\n' "${plat_name}" >pypkg/setup.cfg
rm -rf dist pypkg/dist
"${PYTHON}" -m build --wheel --outdir dist pypkg >/dev/null
ls -lh dist/
echo "built: $(ls dist/*.whl) (plat=${plat_name}, version=${pkg_version})"
