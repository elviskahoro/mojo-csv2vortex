"""Shared CLI name and path helpers (Mojo ``cli.mojo`` mirrors this behavior)."""

from __future__ import annotations

from pathlib import Path

CLI_PROG = "vex"


def default_output_path(input_path: str) -> str:
    return str(Path(input_path).with_suffix(".vortex"))
