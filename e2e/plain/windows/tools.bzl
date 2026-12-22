"""Rules over Microsoft's tools for the tests."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("//rules:rule_tests.bzl", "pack_action")

visibility("private")

def _toolchain_files_impl(ctx):
    files = ctx.attr.toolchain[platform_common.ToolchainInfo].files
    return [DefaultInfo(files = files, runfiles = ctx.runfiles(transitive_files = files))]

toolchain_files = rule(
    implementation = _toolchain_files_impl,
    doc = "Provides every file of one msix_toolchain.",
    attrs = {
        "toolchain": attr.label(mandatory = True, providers = [platform_common.ToolchainInfo]),
    },
)

def _executor_impl(ctx):
    env = analysistest.begin(ctx)
    _, request = pack_action(env)
    asserts.equals(env, [ctx.attr.arch, "makeappx.exe"], request["makeappx"].split("/")[-2:])
    return analysistest.end(env)

executor_test = analysistest.make(
    _executor_impl,
    attrs = {"arch": attr.string(doc = "The arch of the tools that must run.", mandatory = True)},
)
