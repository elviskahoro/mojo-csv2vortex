"""Argument parsing for the vex CLI. Pure and unit-testable (no I/O, no Python)."""

def cli_prog() -> String:
    return "vex"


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
        "usage: " + cli_prog() + " <input.csv> [-o <output.vortex>]\n"
        "  -o, --output  output path (default: input path with .vortex extension)\n"
        "  --overwrite   accepted for compatibility (existing output is always replaced)\n"
        "  -h, --help    show this help"
    )


def default_output_path(input: String) -> String:
    """``path/to/foo.csv`` -> ``path/to/foo.vortex``."""
    var csv_suffix = ".csv"
    if input.endswith(csv_suffix):
        var end = input.byte_length() - csv_suffix.byte_length()
        return input[byte=0:end] + ".vortex"
    return input + ".vortex"


def parse_args(args: List[String]) raises -> Options:
    """Parse CLI args (excluding argv[0]).

    Exactly one positional (input) is required. ``-o`` / ``--output`` set the
    output; otherwise ``default_output_path`` applies. A second positional is
    rejected (use ``-o``).
    """
    var input = String("")
    var output = String("")
    var overwrite = False
    var i = 0
    while i < len(args):
        var arg = args[i]
        if arg == "--overwrite":
            overwrite = True
        elif arg == "-h" or arg == "--help":
            raise Error(usage())
        elif arg == "-o" or arg == "--output":
            if i + 1 >= len(args):
                raise Error("missing argument to " + arg + "\n" + usage())
            if output != "":
                raise Error("duplicate output path\n" + usage())
            output = args[i + 1]
            i += 1
        elif arg.startswith("-") and arg.byte_length() > 1:
            raise Error("unknown flag: " + arg + "\n" + usage())
        elif input == "":
            input = arg^
        else:
            raise Error("unexpected extra argument: " + arg + "\n" + usage())
        i += 1
    if input == "":
        raise Error(usage())
    if output == "":
        output = default_output_path(input)
    return Options(input^, output^, overwrite)


def tmp_output_path(output: String) -> String:
    """Temp path next to the target, so the final rename stays on one filesystem."""
    return output + ".tmp.vortex"