"""Analysis tests of the MSIX rules, against the tools that a module without an accept line gets."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")

visibility("private")

_SETTINGS = {
    "//command_line_option:extra_execution_platforms": [str(Label("//:windows_x86_64"))],
    "//command_line_option:extra_toolchains": [str(Label("//:fake_pwsh_toolchain"))],
    "//command_line_option:platforms": str(Label("//:windows_x86_64")),
}

_BEFORE_HASH = """: the Windows SDK Build Tools license terms are not accepted; read https://aka.ms/WinSDKLicenseURL and accept by adding to the root MODULE.bazel, which also needs a bazel_dep on devhus_rules_msix:

msix = use_extension("@devhus_rules_msix//msix:extensions.bzl", "msix")
msix.accept_license(terms_sha256 = \""""

_HASH_LENGTH = 64

def _license_error_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    messages = [cause.message for cause in target[AnalysisFailureInfo].causes.to_list()]
    asserts.equals(env, 1, len(messages))
    label, _, rest = messages[0].partition(_BEFORE_HASH)
    asserts.true(env, label.endswith(str(target.label)), messages[0])
    asserts.equals(env, _HASH_LENGTH, len(rest.partition('"')[0]), messages[0])
    asserts.equals(env, ")", rest.partition('"')[2].strip(), messages[0])
    return analysistest.end(env)

license_error_test = analysistest.make(
    _license_error_impl,
    config_settings = _SETTINGS,
    expect_failure = True,
)

_GateInfo = provider(doc = "The constraints a gate resolved to.", fields = ["constraints"])

def _gate_impl(ctx):
    return [_GateInfo(constraints = [target.label for target in ctx.attr.gate])]

_gate = rule(
    implementation = _gate_impl,
    doc = "Reports the constraints that a target_compatible_with value resolves to.",
    attrs = {"gate": attr.label_list()},
)

def gate(name, target):
    """Reports the target_compatible_with of a target that is declared earlier in the package."""
    _gate(
        name = name,
        gate = native.existing_rule(target)["target_compatible_with"],
        tags = ["manual"],
    )

def _open_gate_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.equals(env, [], analysistest.target_under_test(env)[_GateInfo].constraints)
    return analysistest.end(env)

open_gate_test = analysistest.make(_open_gate_impl, config_settings = _SETTINGS)

def _stub_impl(ctx):
    executable = ctx.actions.declare_file(ctx.label.name)
    ctx.actions.write(executable, "", is_executable = True)
    return [DefaultInfo(executable = executable)]

stub = rule(
    implementation = _stub_impl,
    doc = "Declares an empty executable of the same name.",
    executable = True,
)
