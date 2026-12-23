"""Analysis tests of the tool repositories, with fake archives."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@rules_dx//core:platform_analysistest.bzl", "platform_analysistest", "platform_target_test")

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
    return platform_analysistest(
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

def _check_unfetched(env, target):
    asserts.equals(env, "none", target[config_common.FeatureFlagInfo].value)

unfetched_tools_test = platform_target_test(
    _check_unfetched,
    config_settings = _settings("//tests:windows_x86_64", "@unfetchable_msix_tools//:all"),
)
