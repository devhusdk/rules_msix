"""Pinned Windows SDK Build Tools and the terms they come under."""

visibility(["//msix/private", "//tests/..."])

BUILDTOOLS_VERSION = "10.0.28000.2957"

BUILDTOOLS_BIN = "10.0.28000.0"

BUILDTOOLS_URL = "https://api.nuget.org/v3-flatcontainer/microsoft.windows.sdk.buildtools/{version}/microsoft.windows.sdk.buildtools.{version}.nupkg".format(version = BUILDTOOLS_VERSION)

BUILDTOOLS_SHA256 = "b7163fc6f636172726d0985963e4f7f11c41afe1c7fdfe78f8051877360ed696"

TERMS_URL = "https://aka.ms/WinSDKLicenseURL"

TERMS_SHA256 = "dd07eb178e00c6bba4148457fc00ff77cd4887eb521d504186fe59c9ec8bbe62"

MIN_VERSION = "10.0.17763.0"

MAX_VERSION_TESTED = "10.0.26100.0"
