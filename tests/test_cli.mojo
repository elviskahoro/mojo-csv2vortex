"""Tests for csv2vortex.cli arg parsing (pure; no Python/Quixote needed)."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from csv2vortex.cli import parse_args, tmp_output_path, usage


def _list(a: String, b: String = "", c: String = "") -> List[String]:
    var out = List[String]()
    if a != "":
        out.append(a)
    if b != "":
        out.append(b)
    if c != "":
        out.append(c)
    return out^


def _expect_error(args: List[String]) -> Bool:
    try:
        _ = parse_args(args)
        return False
    except:
        return True


def test_basic() raises:
    var opts = parse_args(_list("in.csv", "out.vortex"))
    assert_equal(opts.input, "in.csv")
    assert_equal(opts.output, "out.vortex")
    assert_false(opts.overwrite)


def test_overwrite_positions() raises:
    assert_true(
        parse_args(_list("--overwrite", "in.csv", "out.vortex")).overwrite
    )
    assert_true(
        parse_args(_list("in.csv", "out.vortex", "--overwrite")).overwrite
    )


def test_errors() raises:
    assert_true(_expect_error(List[String]()))
    assert_true(_expect_error(_list("only.csv")))
    assert_true(_expect_error(_list("a.csv", "b.vortex", "c")))
    assert_true(_expect_error(_list("--bogus", "a.csv", "b.vortex")))
    assert_true(_expect_error(_list("--help")))


def test_tmp_path() raises:
    assert_equal(tmp_output_path("dir/out.vortex"), "dir/out.vortex.tmp.vortex")
    assert_true("csv2vortex [--overwrite]" in usage())


def main() raises:
    TestSuite[
        test_basic, test_overwrite_positions, test_errors, test_tmp_path
    ]().run()
