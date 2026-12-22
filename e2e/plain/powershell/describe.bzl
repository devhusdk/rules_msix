"""A rule that runs the PowerShell of the execution platform in an action, as msix_package does."""

visibility("private")

def _describe_impl(ctx):
    pwsh = ctx.attr._pwsh[platform_common.ToolchainInfo]
    out = ctx.actions.declare_file(ctx.label.name + ".json")
    ctx.actions.run(
        executable = pwsh.pwsh,
        arguments = ["-NoLogo", "-NoProfile", "-NonInteractive", "-File", ctx.file.script.path, out.path],
        inputs = [ctx.file.script],
        tools = pwsh.all_files,
        outputs = [out],
        mnemonic = "DescribePowerShell",
    )
    return [DefaultInfo(files = depset([out]))]

describe_powershell = rule(
    implementation = _describe_impl,
    doc = "Writes what a script reports about the PowerShell that runs it.",
    attrs = {
        "script": attr.label(doc = "Takes the output path.", allow_single_file = [".ps1"], mandatory = True),
        "_pwsh": attr.label(default = "@rules_powershell//powershell:current_pwsh_toolchain", cfg = "exec"),
    },
)
