"""Windows SDK Build Tools, fetched only for a root module that accepted their license."""

load("@bazel_tools//tools/build_defs/repo:http.bzl", "http_archive")
load(":pins.bzl", "BUILDTOOLS_BIN", "BUILDTOOLS_SHA256", "BUILDTOOLS_URL", "BUILDTOOLS_VERSION", "TERMS_SHA256", "TERMS_URL")
load(":toolchain.bzl", "TOOLCHAIN_TYPE", "UNACCEPTED_TOOLCHAIN_TYPE")

visibility(["//msix", "//tests/..."])

_CPUS = {
    "arm64": str(Label("@platforms//cpu:aarch64")),
    "x64": str(Label("@platforms//cpu:x86_64")),
}

_TOOLCHAIN_BZL = str(Label(":toolchain.bzl"))

_ARCHIVE_HEADER = """load("{bzl}", "msix_toolchain")
"""

_ARCHIVE_ARCH = """
msix_toolchain(
    name = "{arch}",
    files = glob(["bin/{bin}/{arch}/**"]),
    makeappx = "bin/{bin}/{arch}/makeappx.exe",
    signtool = "bin/{bin}/{arch}/signtool.exe",
    version = "{version}",
    visibility = ["//visibility:public"],
)
"""

ARCHIVE_BUILD = _ARCHIVE_HEADER.format(bzl = _TOOLCHAIN_BZL) + "".join([
    _ARCHIVE_ARCH.format(arch = arch, bin = BUILDTOOLS_BIN, version = BUILDTOOLS_VERSION)
    for arch in _CPUS
])

_HUB_UNACCEPTED = """load("{bzl}", "msix_unaccepted_toolchain")

msix_unaccepted_toolchain(
    name = "unaccepted",
    error = {error},
)
"""

_HUB_ARCH = """
toolchain(
    name = "{arch}_toolchain",
    exec_compatible_with = [
        "{os}",
        "{cpu}",
    ],
    toolchain = "{toolchain}",
    toolchain_type = "{type}",
)
"""

def _msix_tools_hub_impl(rctx):
    error = rctx.attr.error
    text = _HUB_UNACCEPTED.format(bzl = _TOOLCHAIN_BZL, error = json.encode(error)) if error else ""
    for arch, cpu in _CPUS.items():
        text += _HUB_ARCH.format(
            arch = arch,
            cpu = cpu,
            os = str(Label("@platforms//os:windows")),
            toolchain = ":unaccepted" if error else "@{}_archive//:{}".format(rctx.original_name, arch),
            type = UNACCEPTED_TOOLCHAIN_TYPE if error else TOOLCHAIN_TYPE,
        )
    rctx.file("BUILD.bazel", text)
    return rctx.repo_metadata(reproducible = True)

msix_tools_hub = repository_rule(
    implementation = _msix_tools_hub_impl,
    doc = "Declares the toolchains to register: those in <name>_archive, or ones that fail with error.",
    attrs = {
        "error": attr.string(doc = "Why the tools are unavailable. Empty when they are usable."),
    },
)

def msix_tools(name, error):
    """Declares the repository of toolchains to register, called from a module extension.

    Args:
        name: the repository name. The tools go in <name>_archive, fetched only when one of them is used.
        error: why the caller does not accept the license, shown by every MSIX target. Empty accepts it.
    """
    msix_tools_hub(name = name, error = error)
    if not error:
        http_archive(
            name = name + "_archive",
            build_file_content = ARCHIVE_BUILD,
            sha256 = BUILDTOOLS_SHA256,
            type = "zip",
            urls = [BUILDTOOLS_URL],
        )

_USE_EXTENSION = 'msix = use_extension("@devhus_rules_msix//msix:extensions.bzl", "msix")\n'

_ACCEPT_LICENSE = 'msix.accept_license(terms_sha256 = "{}")\n'

def license_error(modules, terms_sha256):
    """Returns why the root module does not accept the terms with this hash, or "" when it does."""
    accepted = [tag.terms_sha256 for module in modules if module.is_root for tag in module.tags.accept_license]
    if terms_sha256 in accepted:
        return ""
    line = _ACCEPT_LICENSE.format(terms_sha256)
    if accepted:
        return "the Windows SDK Build Tools license terms changed since the root module accepted them; read " + TERMS_URL + " and re-accept by replacing its accept_license line with:\n\n" + line
    return "the Windows SDK Build Tools license terms are not accepted; read " + TERMS_URL + " and accept by adding to the root MODULE.bazel, which also needs a bazel_dep on devhus_rules_msix:\n\n" + _USE_EXTENSION + line

def _msix_impl(mctx):
    msix_tools(
        name = "msix_tools",
        error = license_error(mctx.modules, TERMS_SHA256),
    )
    return mctx.extension_metadata(reproducible = True)

_accept_license = tag_class(
    doc = "Accepts Microsoft's license terms for the Windows SDK Build Tools. Only the root module's tag counts.",
    attrs = {
        "terms_sha256": attr.string(doc = "Hash of the accepted terms, as shown in the error for an unaccepted license.", mandatory = True),
    },
)

msix = module_extension(
    implementation = _msix_impl,
    doc = "Declares the Windows SDK Build Tools.",
    tag_classes = {"accept_license": _accept_license},
)
