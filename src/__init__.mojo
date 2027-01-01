"""csv2vortex: CSV -> Vortex conversion, Mojo CLI over Python/Quixote.

The Mojo side owns argument parsing, the overwrite check, and publishing the
temp file atomically. The Python side (`python/csv2vortex/convert.py`) owns
PyArrow CSV reading and the Quixote Vortex write.
"""
