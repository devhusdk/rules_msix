"""Builds an msix_package for another platform or with extra copts."""

visibility("private")

def _variant_impl(settings, attr):
    platforms = [str(attr.platform)] if attr.platform else settings["//command_line_option:platforms"]
    return {
        "//command_line_option:copt": settings["//command_line_option:copt"] + attr.copts,
        "//command_line_option:platforms": platforms,
    }

_SETTINGS = [
    "//command_line_option:copt",
    "//command_line_option:platforms",
]

_variant = transition(
    implementation = _variant_impl,
    inputs = _SETTINGS,
    outputs = _SETTINGS,
)

def _msix_variant_impl(ctx):
    files = []
    for file in ctx.files.src:
        link = ctx.actions.declare_file(ctx.label.name + "/" + file.basename)
        ctx.actions.symlink(output = link, target_file = file)
        files.append(link)
    return [DefaultInfo(files = depset(files), runfiles = ctx.runfiles(files = files))]

msix_variant = rule(
    implementation = _msix_variant_impl,
    doc = "Links the files of one target, built for another platform or with extra copts, under its own name.",
    attrs = {
        "copts": attr.string_list(doc = "Copts added for the target."),
        "platform": attr.label(doc = "Target platform. Unset keeps the current one."),
        "src": attr.label(cfg = _variant, doc = "The target to build.", mandatory = True),
    },
)
