"""Analysis tests of the tool repositories, with fake archives."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")

visibility("private")

def _settings(executor, tools):
    return {
        "//command_line_option:extra_execution_platforms": [str(Label(executor))],
        "//command_line_option:extra_toolchains": [str(Label(tools))],
        "//command_line_option:platforms": str(Label("//tests:windows_x86_64")),
    }

def _tools_impl(ctx):
    env = analysistest.begin(ctx)
    runfiles = analysistest.target_under_test(env)[DefaultInfo].default_runfiles.files.to_list()
    tools = ["/".join(file.path.split("/")[-2:]) for file in runfiles]
    asserts.equals(env, [ctx.attr.arch + "/makeappx.exe", ctx.attr.arch + "/signtool.exe"], sorted(tools))
    return analysistest.end(env)

def _tools_test(executor):
    return analysistest.make(
        _tools_impl,
        attrs = {"arch": attr.string(mandatory = True)},
        config_settings = _settings(executor, "@fake_msix_tools//:all"),
    )

tools_on_arm64_test = _tools_test("//tests:windows_aarch64")

tools_on_x64_test = _tools_test("//tests:windows_x86_64")

_UNREGISTERED = Label("//tests:unregistered_toolchain_type")

def _toolchain_user_impl(ctx):
    return [config_common.FeatureFlagInfo(value = "found" if ctx.toolchains[_UNREGISTERED] else "none")]

toolchain_user = rule(
    implementation = _toolchain_user_impl,
    doc = "Resolves a toolchain that has nothing to do with MSIX.",
    toolchains = [config_common.toolchain_type(_UNREGISTERED, mandatory = False)],
)

def _unfetched_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.equals(env, "none", analysistest.target_under_test(env)[config_common.FeatureFlagInfo].value)
    return analysistest.end(env)

unfetched_tools_test = analysistest.make(
    _unfetched_impl,
    config_settings = _settings("//tests:windows_x86_64", "@unfetchable_msix_tools//:all"),
)
