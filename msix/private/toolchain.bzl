"""MSIX tool toolchains, and the compatibility that follows from them."""

visibility("public")

TOOLCHAIN_TYPE = str(Label("//msix:toolchain_type"))

UNACCEPTED_TOOLCHAIN_TYPE = str(Label("//msix:unaccepted_toolchain_type"))

TOOLCHAIN_TYPES = [
    config_common.toolchain_type(TOOLCHAIN_TYPE, mandatory = False),
    config_common.toolchain_type(UNACCEPTED_TOOLCHAIN_TYPE, mandatory = False),
]

_INCOMPATIBLE = [str(Label("@platforms//:incompatible"))]

WINDOWS_WITH_TOOLS = select({
    Label("@platforms//os:windows"): [],
    "//conditions:default": _INCOMPATIBLE,
}) + select({
    Label("//msix:windows_without_tools"): _INCOMPATIBLE,
    "//conditions:default": [],
})

def _msix_toolchain_impl(ctx):
    return [platform_common.ToolchainInfo(
        files = depset(ctx.files.files),
        makeappx = ctx.file.makeappx,
        signtool = ctx.file.signtool,
        version = ctx.attr.version,
    )]

msix_toolchain = rule(
    implementation = _msix_toolchain_impl,
    doc = "Declares makeappx and signtool for one Windows execution arch.",
    attrs = {
        "files": attr.label_list(doc = "Every file the tools load.", allow_files = True, cfg = "exec", mandatory = True),
        "makeappx": attr.label(doc = "makeappx.exe.", allow_single_file = True, cfg = "exec", mandatory = True),
        "signtool": attr.label(doc = "signtool.exe.", allow_single_file = True, cfg = "exec", mandatory = True),
        "version": attr.string(doc = "Windows SDK Build Tools version.", mandatory = True),
    },
)

def _msix_unaccepted_toolchain_impl(ctx):
    return [platform_common.ToolchainInfo(error = ctx.attr.error)]

msix_unaccepted_toolchain = rule(
    implementation = _msix_unaccepted_toolchain_impl,
    doc = "Stands in for the tools while their license is not accepted.",
    attrs = {
        "error": attr.string(doc = "Why the tools are unavailable, and how to accept.", mandatory = True),
    },
)

def msix_toolchain_info(ctx):
    """Returns the MSIX tools of a rule that takes TOOLCHAIN_TYPES, or fails with the reason there are none."""
    tools = ctx.toolchains[TOOLCHAIN_TYPE]
    if tools:
        return tools
    unaccepted = ctx.toolchains[UNACCEPTED_TOOLCHAIN_TYPE]
    if unaccepted:
        fail(str(ctx.label) + ": " + unaccepted.error)
    fail(str(ctx.label) + ": the MSIX tools need a Windows x86_64 or arm64 execution platform, and this build has none")

def _msix_signtool_impl(ctx):
    tools = msix_toolchain_info(ctx)
    return [DefaultInfo(
        files = depset([tools.signtool]),
        runfiles = ctx.runfiles(transitive_files = tools.files),
    )]

msix_signtool = rule(
    implementation = _msix_signtool_impl,
    doc = "Provides the signtool that runs on the execution platform.",
    toolchains = TOOLCHAIN_TYPES,
)

def _msix_tools_flag_impl(ctx):
    resolved = ctx.toolchains[TOOLCHAIN_TYPE] or ctx.toolchains[UNACCEPTED_TOOLCHAIN_TYPE]
    return [config_common.FeatureFlagInfo(value = "true" if resolved else "false")]

msix_tools_flag = rule(
    implementation = _msix_tools_flag_impl,
    doc = "Reports whether an execution platform offers the MSIX tools, accepted or not.",
    toolchains = TOOLCHAIN_TYPES,
)
