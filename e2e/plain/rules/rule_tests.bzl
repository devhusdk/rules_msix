"""Analysis tests of the MSIX rules, against fake tools or the unaccepted ones this module registers."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@devhus_rules_msix//msix:defs.bzl", "MsixInfo", "msix_package")

visibility("private")

_WINDOWS_ARM64 = "//:windows_aarch64"

_WINDOWS_X64 = "//:windows_x86_64"

_FAKE_SHELLS = [
    "//rules:fake_pwsh_toolchain",
    "//rules:fake_sh_toolchain",
]

_FAKE_TOOLS = "//rules:fake_msix_toolchain"

def _settings(platform, toolchains = _FAKE_SHELLS + [_FAKE_TOOLS]):
    return {
        "//command_line_option:extra_execution_platforms": [str(Label(_WINDOWS_X64))],
        "//command_line_option:extra_toolchains": [str(Label(toolchain)) for toolchain in toolchains],
        "//command_line_option:platforms": str(Label(platform)),
    }

def _basenames(files):
    return [file.basename for file in files.to_list()]

def _failure_impl(ctx):
    env = analysistest.begin(ctx)
    asserts.expect_failure(env, ctx.attr.error)
    return analysistest.end(env)

def _failure_test(settings):
    return analysistest.make(
        _failure_impl,
        attrs = {"error": attr.string(doc = "Part of the expected error.", mandatory = True)},
        config_settings = settings,
        expect_failure = True,
    )

failure_test = _failure_test(_settings(_WINDOWS_X64))

x86_32_failure_test = _failure_test(_settings("//:windows_x86_32"))

_UNACCEPTED_BEFORE_HASH = """: the Windows SDK Build Tools license terms are not accepted; read https://aka.ms/WinSDKLicenseURL and accept by adding to the root MODULE.bazel, which also needs a bazel_dep on devhus_rules_msix:

msix = use_extension("@devhus_rules_msix//msix:extensions.bzl", "msix")
msix.accept_license(terms_sha256 = \""""

_HASH_LENGTH = 64

def _unaccepted_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    messages = [cause.message for cause in target[AnalysisFailureInfo].causes.to_list()]
    asserts.equals(env, 1, len(messages))
    label, _, rest = messages[0].partition(_UNACCEPTED_BEFORE_HASH)
    asserts.true(env, label.endswith(str(target.label)), messages[0])
    asserts.equals(env, _HASH_LENGTH, len(rest.partition('"')[0]), messages[0])
    asserts.equals(env, ")", rest.partition('"')[2].strip(), messages[0])
    return analysistest.end(env)

unaccepted_failure_test = analysistest.make(
    _unaccepted_impl,
    config_settings = _settings(_WINDOWS_X64, _FAKE_SHELLS),
    expect_failure = True,
)

def package_fixture(name, **kwargs):
    """Declares a package that only the analysis tests build."""
    msix_package(**({
        "binary": ":app",
        "identity_name": "Example.App",
        "logo": "//:fixtures/logo.png",
        "name": name,
        "notice": ["//:fixtures/NOTICE.txt"],
        "publisher": "CN=Example App, O=Example",
        "tags": ["manual"],
        "version": "1.0.0.0",
    } | kwargs))

def _pack_action(env):
    """Returns the packaging action and its decoded request."""
    actions = analysistest.target_actions(env)
    pack = [action for action in actions if action.mnemonic == "MsixPackage"][0]
    request = [action for action in actions if action.outputs.to_list()[0].path == pack.argv[-1]][0]
    return pack, json.decode(request.content)

def _package_impl(ctx):
    env = analysistest.begin(ctx)
    pack, request = _pack_action(env)
    asserts.equals(env, "pwsh.exe", pack.argv[0].split("/")[-1])
    asserts.equals(env, "pack.ps1", pack.argv[-2].split("/")[-1])
    asserts.equals(env, None, pack.env.get("PATH"))
    asserts.equals(env, ctx.attr.arch, request["arch"])
    asserts.equals(env, "Example App", request["publisher_display_name"])
    asserts.true(env, request["makeappx"].endswith("/makeappx.exe"), request["makeappx"])
    asserts.equals(
        env,
        {
            "Assets/logo.png": "logo",
            "app.exe": "exe",
            "library.dll": "lib",
            "licenses/NOTICE.txt": "notice",
            "share/fixtures/greeting.txt": "data",
        },
        {file["dest"]: file["kind"] for file in request["files"]},
    )
    inputs = [file.path for file in pack.inputs.to_list()]
    for path in [file["src"] for file in request["files"]] + [request["makeappx"], pack.argv[-1], pack.argv[-2]]:
        asserts.true(env, path in inputs, path + " is not an input")
    asserts.equals(env, ["package.msix", "package.msix.identity.json"], sorted(_basenames(pack.outputs)))
    info = analysistest.target_under_test(env)[MsixInfo]
    asserts.equals(env, ctx.attr.arch, info.arch)
    asserts.equals(env, [request["package"], request["identity"]], [info.package.path, info.identity.path])
    return analysistest.end(env)

def _package_test(platform):
    return analysistest.make(
        _package_impl,
        attrs = {"arch": attr.string(mandatory = True)},
        config_settings = _settings(platform),
    )

package_on_x64_test = _package_test(_WINDOWS_X64)

package_on_arm64_test = _package_test(_WINDOWS_ARM64)

def _arch_impl(ctx):
    env = analysistest.begin(ctx)
    _, request = _pack_action(env)
    asserts.equals(env, ctx.attr.arch, request["arch"])
    return analysistest.end(env)

def _arch_test(platform):
    return analysistest.make(
        _arch_impl,
        attrs = {"arch": attr.string(mandatory = True)},
        config_settings = _settings(platform),
    )

arch_on_x64_test = _arch_test(_WINDOWS_X64)

arch_on_arm64_test = _arch_test(_WINDOWS_ARM64)

def _runfiles_impl(ctx):
    env = analysistest.begin(ctx)
    _, request = _pack_action(env)
    libs = {file["dest"]: file["src"].split("/bin/")[-1] for file in request["files"] if file["kind"] == "lib"}
    asserts.equals(env, ctx.attr.expected, libs)
    return analysistest.end(env)

runfiles_test = analysistest.make(
    _runfiles_impl,
    attrs = {"expected": attr.string_dict(doc = "Packaged DLLs and the files they come from.", mandatory = True)},
    config_settings = _settings(_WINDOWS_X64),
)

def _files_impl(ctx):
    env = analysistest.begin(ctx)
    _, request = _pack_action(env)
    asserts.equals(env, ctx.attr.expected, sorted([file["dest"] for file in request["files"] if file["kind"] == ctx.attr.kind]))
    return analysistest.end(env)

files_test = analysistest.make(
    _files_impl,
    attrs = {
        "expected": attr.string_list(mandatory = True),
        "kind": attr.string(mandatory = True),
    },
    config_settings = _settings(_WINDOWS_X64),
)

def _sign_impl(ctx):
    env = analysistest.begin(ctx)
    target = analysistest.target_under_test(env)
    environment = target[RunEnvironmentInfo].environment
    package = [path.split("/")[-1] for path in environment["MSIX_PACKAGE"].split(" ")]
    asserts.equals(env, ["package.msix", "package.msix.identity.json"], sorted(package))
    asserts.true(env, environment["MSIX_SIGNTOOL"].endswith("/signtool.exe"), environment["MSIX_SIGNTOOL"])
    asserts.equals(env, "greeting.txt", environment["EXTRA"].split("/")[-1])
    asserts.false(env, "MSIX_PFX_PASSWORD" in environment, "the password is fixed at build time")
    runfiles = _basenames(target[DefaultInfo].default_runfiles.files)
    for name in ["Runfiles.psm1", "greeting.txt", "makeappx.exe", "package.msix", "package.msix.identity.json", "sign.ps1", "signtool.exe"]:
        asserts.true(env, name in runfiles, name + " is not a runfile")
    built = _basenames(target[DefaultInfo].files)
    asserts.equals(env, [], [name for name in built if name.endswith(".msix")])
    return analysistest.end(env)

sign_test = analysistest.make(_sign_impl, config_settings = _settings(_WINDOWS_X64))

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

def _gate_test_impl(ctx):
    env = analysistest.begin(ctx)
    expected = [Label("@platforms//:incompatible")] if ctx.attr.incompatible else []
    asserts.equals(env, expected, analysistest.target_under_test(env)[_GateInfo].constraints)
    return analysistest.end(env)

def _gate_test(settings):
    return analysistest.make(
        _gate_test_impl,
        attrs = {"incompatible": attr.bool(mandatory = True)},
        config_settings = settings,
    )

_LINUX = str(Label("//:linux_riscv64"))

gate_on_linux_test = _gate_test(_settings("//:linux_riscv64"))

gate_without_tools_test = _gate_test(_settings(_WINDOWS_X64) | {
    "//command_line_option:extra_execution_platforms": [_LINUX],
    "//command_line_option:host_platform": _LINUX,
})

gate_with_tools_test = _gate_test(_settings(_WINDOWS_X64))

gate_unaccepted_test = _gate_test(_settings(_WINDOWS_X64, _FAKE_SHELLS))
