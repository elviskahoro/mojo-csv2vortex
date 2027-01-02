"""``python -m csv2vortex`` entry point (used by CI portable bundles)."""

from __future__ import annotations

import os
import sys
from pathlib import Path

from csv2vortex._cli import CLI_PROG, default_output_path
from csv2vortex.convert import convert_csv

USAGE = (
    f"usage: {CLI_PROG} [--overwrite] <input.csv> [-o <output.vortex>]\n"
    "  -o, --output  output path (default: input path with .vortex extension)\n"
    "  --overwrite   replace the output file if it already exists\n"
    "  -h, --help    show this help"
)


def _parse(argv: list[str]) -> tuple[Path, Path, bool]:
    overwrite = False
    inp: str | None = None
    out: str | None = None
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg == "--overwrite":
            overwrite = True
        elif arg in ("-h", "--help"):
            print(USAGE)
            raise SystemExit(0)
        elif arg in ("-o", "--output"):
            if i + 1 >= len(argv):
                print(f"missing argument to {arg}\n{USAGE}")
                raise SystemExit(2)
            if out is not None:
                print(f"duplicate output path\n{USAGE}")
                raise SystemExit(2)
            out = argv[i + 1]
            i += 1
        elif arg.startswith("-") and len(arg) > 1:
            print(f"unknown flag: {arg}\n{USAGE}")
            raise SystemExit(2)
        elif inp is None:
            inp = arg
        else:
            print(f"unexpected extra argument: {arg}\n{USAGE}")
            raise SystemExit(2)
        i += 1
    if inp is None:
        print(USAGE)
        raise SystemExit(2)
    if out is None:
        out = default_output_path(inp)
    return Path(inp), Path(out), overwrite


def main() -> None:
    inp, out, overwrite = _parse(sys.argv[1:])
    if not inp.is_file():
        print(f"{CLI_PROG}: input not found: {inp}", file=sys.stderr)
        raise SystemExit(1)
    if out.exists() and not overwrite:
        print(
            f"{CLI_PROG}: output already exists (pass --overwrite to replace): {out}",
            file=sys.stderr,
        )
        raise SystemExit(1)
    tmp = Path(str(out) + ".tmp.vortex")
    try:
        convert_csv(str(inp), str(tmp))
        os.replace(tmp, out)
    except Exception as exc:
        tmp.unlink(missing_ok=True)
        print(exc, file=sys.stderr)
        raise SystemExit(1) from exc
    print(f"{CLI_PROG}: wrote {out}")


if __name__ == "__main__":
    main()
