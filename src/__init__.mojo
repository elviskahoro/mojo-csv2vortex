"""csv2vortex: CSV -> Vortex conversion, Mojo CLI over native libvex_bridge.

The Mojo side owns argument parsing and publishing the temp file atomically
(an existing output is replaced only after the new write verifies). The native side (`native/vex_convert.cc`, Arrow C++
CSV + Quixote Vortex) owns CSV reading and the Vortex write. No Python is
linked into or required by the `vex` binary; the `python/` package remains
only as a test/CI reference implementation.
"""
