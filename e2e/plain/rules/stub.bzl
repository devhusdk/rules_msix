"""Placeholder tools and executables for targets that are only analyzed."""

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

def _stub_msix_tools_impl(ctx):
    return [platform_common.ToolchainInfo(
        files = depset([ctx.file.makeappx, ctx.file.signtool]),
        makeappx = ctx.file.makeappx,
        signtool = ctx.file.signtool,
        version = "0.0.0.0",
    )]

stub_msix_tools = rule(
    implementation = _stub_msix_tools_impl,
    doc = "Stands in for Microsoft's tools.",
    attrs = {
        "makeappx": attr.label(allow_single_file = True, cfg = "exec", doc = "makeappx.exe.", mandatory = True),
        "signtool": attr.label(allow_single_file = True, cfg = "exec", doc = "signtool.exe.", mandatory = True),
    },
)
