"""Console-script entry point (`csv2vortex` / `vex`): exec the bundled binary."""

from __future__ import annotations

import sys

from csv2vortex import _main


def main() -> None:
    raise SystemExit(_main(sys.argv[1:]))


if __name__ == "__main__":
    main()
