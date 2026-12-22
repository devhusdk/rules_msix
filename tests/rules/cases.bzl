"""Packages that differ from the default fixture in a few attributes, and what each must give."""

load(":rule_tests.bzl", "failure_test", "files_test", "package_fixture")

visibility("private")

_PACKAGED_FILES = {
    "collected_data": {
        "attrs": {"data": [":greeting_group"]},
        "expected": ["share/greeting.txt"],
        "kind": "data",
    },
    "data": {
        "attrs": {"data": [
            "//:README.md",
            "//tests:fixtures/greeting.txt",
            "@rules_powershell//powershell:defs.bzl",
        ]},
        "expected": [
            "share/README.md",
            "share/defs.bzl",
            "share/fixtures/greeting.txt",
        ],
        "kind": "data",
    },
    "libs": {
        "attrs": {"libs": [
            ":library",
            ":plugin",
        ]},
        "expected": [
            "library.dll",
            "plugin.dll",
        ],
        "kind": "lib",
    },
    "repeated_notice": {
        "attrs": {"notice": [
            ":greeting_group",
            "//tests:fixtures/greeting.txt",
        ]},
        "expected": ["licenses/greeting.txt"],
        "kind": "notice",
    },
}

_FAILURES = {
    "alias": {
        "attrs": {"alias": "app"},
        "error": "alias 'app' must be a file name that ends with .exe",
    },
    "application_id": {
        "attrs": {"application_id": "2App"},
        "error": "application_id '2App' must be",
    },
    "binary_not_exe": {
        "attrs": {"binary": ":text"},
        "error": ":text has no .exe executable",
    },
    "identity_name": {
        "attrs": {"identity_name": "ab"},
        "error": "identity_name 'ab' must be",
    },
    "lib_clash": {
        "attrs": {"libs": [
            ":library",
            ":other_library",
        ]},
        "error": "libs @@//tests/rules:other_library and libs @@//tests/rules:library both provide library.dll",
    },
    "lib_not_dll": {
        "attrs": {"libs": [":text"]},
        "error": ":text has no .dll",
    },
    "max_version_tested": {
        "attrs": {"max_version_tested": "10.0.<.0"},
        "error": "max_version_tested '10.0.<.0' parts must be numbers",
    },
    "min_version": {
        "attrs": {"min_version": "10.0"},
        "error": "min_version '10.0' must have four parts",
    },
    "notice_clash": {
        "attrs": {"notice": [
            ":other_notice",
            "//tests:fixtures/NOTICE.txt",
        ]},
        "error": "both map to licenses/NOTICE.txt",
    },
    "publisher": {
        "attrs": {"publisher": "Example"},
        "error": "publisher 'Example' must be a distinguished name",
    },
    "runfiles_clash": {
        "attrs": {
            "binary": ":app_with_other_library",
            "libs": [":library"],
        },
        "error": "libs @@//tests/rules:library and runfiles @@//tests/rules:other_library both provide library.dll",
    },
    "two_platforms": {
        "attrs": {"platforms": [
            "//tests:windows_aarch64",
            "//tests:windows_x86_64",
        ]},
        "error": "platforms takes at most one platform, got 2",
    },
    "version": {
        "attrs": {"version": "1.0.0"},
        "error": "version '1.0.0' must have four parts",
    },
}

def files_tests(name):
    """Declares the tests of the files a package holds."""
    for case_name, case in _PACKAGED_FILES.items():
        package_fixture(name = case_name + "_package", **case["attrs"])
        files_test(
            name = case_name + "_files_test",
            size = "small",
            expected = case["expected"],
            kind = case["kind"],
            target_under_test = case_name + "_package",
        )
    native.test_suite(
        name = name,
        tests = [case_name + "_files_test" for case_name in _PACKAGED_FILES],
    )

def failure_tests(name):
    """Declares the tests of rejected attributes."""
    for case_name, case in _FAILURES.items():
        package_fixture(name = case_name + "_bad_package", **case["attrs"])
        failure_test(
            name = case_name + "_failure_test",
            size = "small",
            error = case["error"],
            target_under_test = case_name + "_bad_package",
        )
    native.test_suite(
        name = name,
        tests = [case_name + "_failure_test" for case_name in _FAILURES],
    )
