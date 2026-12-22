"""Placeholder executables for targets that are only analyzed."""

visibility("private")

def _stub_impl(ctx):
    executable = ctx.actions.declare_file(ctx.attr.out)
    ctx.actions.write(executable, "", is_executable = True)
    return [DefaultInfo(
        executable = executable,
        files = depset([executable]),
        runfiles = ctx.runfiles(files = ctx.files.data),
    )]

stub = rule(
    implementation = _stub_impl,
    doc = "Declares an empty executable.",
    attrs = {
        "data": attr.label_list(allow_files = True, doc = "Files added to the runfiles."),
        "out": attr.string(doc = "Output file name.", mandatory = True),
    },
    executable = True,
)
