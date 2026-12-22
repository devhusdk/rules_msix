"""The msix_sign macro."""

load("@rules_powershell//powershell:defs.bzl", "pwsh_binary")
load(":toolchain.bzl", "WINDOWS_WITH_TOOLS")
load(":validate.bzl", "msix_sign_errors")

visibility(["//msix"])

_SIGNTOOL = str(Label(":signtool"))

def msix_sign_attrs(package, data = None, deps = None, env = None, target_compatible_with = None):
    """Returns the attributes that make a PowerShell binary sign a copy of one MSIX package."""
    package = str(package)
    return {
        "data": [package, _SIGNTOOL] + (data or []),
        "deps": [Label("@rules_powershell//powershell/runfiles")] + (deps or []),
        "env": dict(env or {}) | {
            "MSIX_PACKAGE": "$(rlocationpaths " + package + ")",
            "MSIX_SIGNTOOL": "$(rlocationpaths " + _SIGNTOOL + ")",
        },
        "srcs": [Label(":sign.ps1")],
        "target_compatible_with": WINDOWS_WITH_TOOLS + (target_compatible_with or []),
    }

def msix_sign(name, package, data = None, deps = None, env = None, target_compatible_with = None, **kwargs):
    """Declares a run target that signs a copy of one MSIX package."""
    errors = msix_sign_errors(kwargs)
    if errors:
        fail("msix_sign " + str(native.package_relative_label(name)) + ": " + "; ".join(errors))
    pwsh_binary(
        name = name,
        **(kwargs | msix_sign_attrs(package, data, deps, env, target_compatible_with))
    )
