"""Tests for csv2vortex.cli arg parsing (pure; no Python/Quixote needed)."""

from std.testing import TestSuite, assert_equal, assert_false, assert_true

from csv2vortex.cli import (
    cli_prog,
    default_output_path,
    parse_args,
    tmp_output_path,
    usage,
)


def _list(
    a: String, b: String = "", c: String = "", d: String = "", e: String = ""
) -> List[String]:
    var out = List[String]()
    if a != "":
        out.append(a)
    if b != "":
        out.append(b)
    if c != "":
        out.append(c)
    if d != "":
        out.append(d)
    if e != "":
        out.append(e)
    return out^


def _expect_error(args: List[String]) -> Bool:
    try:
        _ = parse_args(args)
        return False
    except:
        return True


def test_basic_with_output_flag() raises:
    var opts = parse_args(_list("in.csv", "-o", "out.vortex"))
    assert_equal(opts.input, "in.csv")
    assert_equal(opts.output, "out.vortex")
    assert_false(opts.overwrite)


def test_default_output() raises:
    var opts = parse_args(_list("input.csv"))
    assert_equal(opts.input, "input.csv")
    assert_equal(opts.output, "input.vortex")


def test_overwrite_positions() raises:
    assert_true(parse_args(_list("--overwrite", "in.csv", "-o", "out.vortex")).overwrite)
    assert_true(parse_args(_list("in.csv", "-o", "out.vortex", "--overwrite")).overwrite)


def test_errors() raises:
    assert_true(_expect_error(List[String]()))
    assert_true(_expect_error(_list("in.csv", "out.vortex")))
    assert_true(_expect_error(_list("a.csv", "b.vortex", "c")))
    assert_true(_expect_error(_list("--bogus", "a.csv")))
    assert_true(_expect_error(_list("--help")))
    assert_true(_expect_error(_list("a.csv", "-o")))
    assert_true(_expect_error(_list("a.csv", "-o", "x.vortex", "-o", "y.vortex")))


def test_tmp_path() raises:
    assert_equal(default_output_path("dir/in.csv"), "dir/in.vortex")
    assert_equal(tmp_output_path("dir/out.vortex"), "dir/out.vortex.tmp.vortex")
    assert_true(cli_prog() + " [--overwrite]" in usage())


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()