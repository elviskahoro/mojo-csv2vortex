#!/usr/bin/env bash
# Clean-env smoke is the gate (mojo-python-extensions skill): install the
# built wheel into a fresh venv (no pixi/Mojo on PATH) and convert via
# both the Python API and the console script.
set -euo pipefail
[[ -n ${1:-} ]] || {
	echo "usage: smoke_wheel.sh <dist/*.whl>" >&2
	exit 2
}
# Resolve before sourcing ci_cd_root.sh, which cd's to the package root
# and would break a repo-root-relative wheel path (monorepo layout).
WHEEL="$(realpath "$1")"
source "$(dirname "$0")/ci_cd_root.sh"
SMOKE="$(mktemp -d)"
trap 'rm -rf "${SMOKE}"' EXIT

python3 -m venv "${SMOKE}/venv"
"${SMOKE}/venv/bin/pip" install -q "${WHEEL}"

SAMPLE="${PWD}/tests/sample.csv"
cd "${SMOKE}"
env -i PATH="${SMOKE}/venv/bin:/usr/bin:/bin" HOME="${SMOKE}" \
	"${SMOKE}/venv/bin/python" -c "
from pathlib import Path
from csv2vortex import convert_csv

out = convert_csv('${SAMPLE}', 'api.vortex')
assert out.is_file() and out.stat().st_size > 0, out
print('api convert ok:', out, out.stat().st_size, 'bytes')
"
env -i PATH="${SMOKE}/venv/bin:/usr/bin:/bin" HOME="${SMOKE}" \
	"${SMOKE}/venv/bin/csv2vortex" "${SAMPLE}" -o cli.vortex
test -s cli.vortex && echo "wheel smoke ok: ${WHEEL##*/}"
"${SMOKE}/venv/bin/pip" show csv2vortex | sed -n '1,4p'
