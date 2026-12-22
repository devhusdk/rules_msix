"""Hands GitHub workflow files to the dx quality checks."""

load("@rules_dx//core/quality:sources.bzl", "quality_sources_info")

visibility("//")

def _github_workflows_impl(ctx):
    return [
        DefaultInfo(files = depset(ctx.files.srcs)),
        quality_sources_info({"github_workflow": ctx.files.srcs}, str(ctx.label)),
    ]

github_workflows = rule(
    implementation = _github_workflows_impl,
    doc = "GitHub workflows that dx check formats and lints.",
    attrs = {"srcs": attr.label_list(doc = "The workflow files.", allow_files = [".yml"], mandatory = True)},
)
