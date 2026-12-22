"""Unit tests of the license check, the attribute checks and the publisher parser."""

load("@bazel_skylib//lib:unittest.bzl", "asserts", "unittest")
load("//msix/private:package.bzl", "publisher_cn")
load("//msix/private:repos.bzl", "license_error")
load("//msix/private:validate.bzl", "msix_alias_errors", "msix_application_errors", "msix_identity_errors", "msix_publisher_errors", "msix_sign_errors", "msix_version_errors")

visibility("private")

_CURRENT = "current-terms"

_UNACCEPTED = """the Windows SDK Build Tools license terms are not accepted; read https://aka.ms/WinSDKLicenseURL and accept by adding to the root MODULE.bazel, which also needs a bazel_dep on devhus_rules_msix:

msix = use_extension("@devhus_rules_msix//msix:extensions.bzl", "msix")
msix.accept_license(terms_sha256 = "current-terms")
"""

_OUTDATED = """the Windows SDK Build Tools license terms changed since the root module accepted them; read https://aka.ms/WinSDKLicenseURL and re-accept by replacing its accept_license line with:

msix.accept_license(terms_sha256 = "current-terms")
"""

def _module(is_root, *hashes):
    return struct(
        is_root = is_root,
        tags = struct(accept_license = [struct(terms_sha256 = hash) for hash in hashes]),
    )

def _license_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, _UNACCEPTED, license_error([_module(True), _module(False)], _CURRENT))
    asserts.equals(env, _OUTDATED, license_error([_module(True, "old-terms")], _CURRENT))
    asserts.equals(env, "", license_error([_module(True, _CURRENT)], _CURRENT))
    asserts.equals(env, "", license_error([_module(True, "old-terms", _CURRENT)], _CURRENT))
    asserts.equals(env, _UNACCEPTED, license_error([_module(True), _module(False, _CURRENT)], _CURRENT))
    asserts.equals(env, _OUTDATED, license_error([_module(True, "old-terms"), _module(False, _CURRENT)], _CURRENT))
    return unittest.end(env)

_license_test = unittest.make(_license_impl)

_CHECKS = [
    (msix_alias_errors, ["", "contoso-app.exe"], ["contoso", "bin\\contoso.exe", ".exe"]),
    (msix_application_errors, ["App.Main2", "A" * 64], ["2App", "App.", "", "A" * 65]),
    (msix_identity_errors, ["Contoso.App-2", "abc", "a" * 50], ["ab", "Contoso App", "a" * 51]),
    (msix_publisher_errors, ["CN=Contoso, O=Contoso"], ["O=Contoso"]),
    (msix_version_errors, ["1.2.3.0", "65535.0.0.65535"], ["1.2.3", "1.2.3.65536", "1.2.x.0", "1..3.0", '1.0.0.0"/><x a="']),
]

def _validation_impl(ctx):
    env = unittest.begin(ctx)
    for check, valid, invalid in _CHECKS:
        for value in valid:
            asserts.equals(env, [], check(value))
        for value in invalid:
            errors = check(value)
            asserts.true(env, len(errors) == 1 and "'" + value + "'" in errors[0], "{} gives {}".format(value, errors))
    return unittest.end(env)

_validation_test = unittest.make(_validation_impl)

def _sign_impl(ctx):
    env = unittest.begin(ctx)
    asserts.equals(env, [], msix_sign_errors({"tags": ["manual"]}))
    errors = msix_sign_errors({"srcs": ["mine.ps1"]})
    asserts.true(env, len(errors) == 1 and errors[0].startswith("srcs cannot be set"), str(errors))
    return unittest.end(env)

_sign_test = unittest.make(_sign_impl)

_COMMON_NAMES = {
    "CN=A+O=B": "A",
    "CN=Acme\\, Inc, O=Acme": "Acme, Inc",
    "CN=Back\\\\slash": "Back\\slash",
    "CN=Contoso App, O=Contoso": "Contoso App",
    "CN=Solo": "Solo",
    'CN="Acme, Inc", O=x': "Acme, Inc",
}

def _publisher_cn_impl(ctx):
    env = unittest.begin(ctx)
    for publisher, name in _COMMON_NAMES.items():
        asserts.equals(env, name, publisher_cn(publisher))
    return unittest.end(env)

_publisher_cn_test = unittest.make(_publisher_cn_impl)

def unit_tests(name):
    """Declares the unit tests and a suite that runs them."""
    unittest.suite(name, _license_test, _validation_test, _publisher_cn_test, _sign_test)
