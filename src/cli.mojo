"""Argument parsing for csv2vortex. Pure and unit-testable (no I/O, no Python)."""


struct Options(Copyable, Movable):
    var input: String
    var output: String
    var overwrite: Bool

    def __init__(out self, var input: String, var output: String, overwrite: Bool):
        self.input = input^
        self.output = output^
        self.overwrite = overwrite


def usage() -> String:
    return (
        "usage: csv2vortex [--overwrite] <input.csv> <output.vortex>\n"
        "  --overwrite   replace the output file if it already exists\n"
        "  -h, --help    show this help"
    )


def parse_args(args: List[String]) raises -> Options:
    """Parse CLI args (excluding argv[0]).

    Exactly two positionals (input, output) are required. `--overwrite` may
    appear anywhere; unknown `--flags` are an error, not silently ignored.
    """
    var input = String("")
    var output = String("")
    var overwrite = False
    for i in range(len(args)):
        var arg = args[i]
        if arg == "--overwrite":
            overwrite = True
        elif arg == "-h" or arg == "--help":
            raise Error(usage())
        elif arg.startswith("-") and arg.byte_length() > 1:
            raise Error("unknown flag: " + arg + "\n" + usage())
        elif input == "":
            input = arg^
        elif output == "":
            output = arg^
        else:
            raise Error("unexpected extra argument: " + arg + "\n" + usage())
    if input == "" or output == "":
        raise Error(usage())
    return Options(input^, output^, overwrite)


def tmp_output_path(output: String) -> String:
    """Temp path next to the target, so the final rename stays on one filesystem."""
    return output + ".tmp.vortex"
