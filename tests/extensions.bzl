"""MSIX tool repositories for the tests, laid out like Microsoft's archive but holding fake tools."""

load("//msix/private:pins.bzl", "BUILDTOOLS_BIN")
load("//msix/private:repos.bzl", "ARCHIVE_BUILD", "msix_tools_hub")

visibility("private")

def _fake_archive_impl(rctx):
    for arch in ["arm64", "x64"]:
        for tool in ["makeappx.exe", "signtool.exe"]:
            rctx.file("bin/{}/{}/{}".format(BUILDTOOLS_BIN, arch, tool), "fake")
    rctx.file("BUILD.bazel", ARCHIVE_BUILD)
    return rctx.repo_metadata(reproducible = True)

_fake_archive = repository_rule(implementation = _fake_archive_impl)

def _unfetchable_archive_impl(_rctx):
    fail("a build without MSIX targets fetched the MSIX tools")

_unfetchable_archive = repository_rule(implementation = _unfetchable_archive_impl)

def _test_repos_impl(mctx):
    msix_tools_hub(name = "fake_msix_tools")
    _fake_archive(name = "fake_msix_tools_archive")
    msix_tools_hub(name = "unfetchable_msix_tools")
    _unfetchable_archive(name = "unfetchable_msix_tools_archive")
    return mctx.extension_metadata(reproducible = True)

test_repos = module_extension(implementation = _test_repos_impl)
