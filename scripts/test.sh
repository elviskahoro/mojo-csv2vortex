#!/usr/bin/env bash
# Run Mojo tests + Python tests. The Python round-trip test needs a
# source-built Quixote with Vortex (scripts/build_quixote_vortex.sh); it
# skips loudly when that is missing instead of passing silently.
set -uo pipefail
shopt -s nullglob
cd "$(dirname "${0}")/.." || exit 1
mkdir -p build
ln -sfn ../src build/csv2vortex

fail=0
for f in tests/test_*.mojo; do
	echo "== ${f}"
	mojo run -I build -I . "${f}" || fail=1
done

echo "== tests/python/test_convert.py"
PYTHONPATH="python${PYTHONPATH:+:${PYTHONPATH}}" \
	python3 -m pytest tests/python/test_convert.py -q || fail=1

exit "${fail}"
