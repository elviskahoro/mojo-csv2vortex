"""Convert CSV to Vortex via the bundled native converter.

Thin shim over the bundled Mojo binary (`_binary/bin/csv2vortex-bin` +
`_binary/lib/libvex_bridge.*`); no Python/pixi/Quixote install needed.
"""

from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

__all__ = ["Csv2VortexError", "binary_path", "convert_csv"]

_BINARY = Path(__file__).parent / "_binary"
_BIN = _BINARY / "bin" / "csv2vortex-bin"
_LIB = _BINARY / "lib"
_BRIDGE_NAMES = ("libvex_bridge.dylib", "libvex_bridge.so")


class Csv2VortexError(RuntimeError):
    """Bundled converter missing, or conversion failed."""


def binary_path() -> Path:
    """Path to the bundled converter binary."""
    return _BIN


def _bridge_lib() -> Path:
    for name in _BRIDGE_NAMES:
        candidate = _LIB / name
        if candidate.is_file():
            return candidate
    raise Csv2VortexError(
        f"bundled libvex_bridge not found under {_LIB}; "
        "the wheel was built without the native bundle "
        "(run scripts/prepare_portable_bundle.sh + scripts/build_wheel.sh)",
    )


def _env() -> dict[str, str]:
    env = dict(os.environ)
    lib = str(_LIB)
    for key in ("DYLD_LIBRARY_PATH", "LD_LIBRARY_PATH"):
        env[key] = lib + (os.pathsep + env[key] if env.get(key) else "")
    env.setdefault("VEX_BRIDGE_LIB", str(_bridge_lib()))
    return env


def convert_csv(input_path: str | Path, output_path: str | Path | None = None) -> Path:
    """Convert `input_path` (CSV) to Vortex; returns the output path.

    Default output: input path with a `.vortex` suffix. The bundled binary
    writes to `<output>.tmp.vortex`, verifies by read-back, then renames —
    a failed conversion leaves no partial output and never touches an
    existing one. Raises `Csv2VortexError` on failure (binary exit != 0).
    """
    src = Path(input_path)
    if not src.is_file():
        raise Csv2VortexError(f"input CSV not found: {src}")
    if not _BIN.is_file():
        raise Csv2VortexError(f"bundled converter binary not found: {_BIN}")
    out = Path(output_path) if output_path is not None else src.with_suffix(".vortex")
    proc = subprocess.run(
        [str(_BIN), str(src), "-o", str(out)],
        env=_env(),
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()
        raise Csv2VortexError(detail or f"csv2vortex failed (exit {proc.returncode})")
    return out


def _main(argv: list[str] | None = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)
    if not _BIN.is_file():
        print(
            f"csv2vortex: bundled converter binary not found: {_BIN}",
            file=sys.stderr,
        )
        return 1
    proc = subprocess.run([str(_BIN), *args], env=_env(), check=False)
    return proc.returncode


if __name__ == "__main__":
    raise SystemExit(_main())
