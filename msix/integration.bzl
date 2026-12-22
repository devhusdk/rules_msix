"""Building blocks for rule sets that wrap the MSIX rules."""

load("//msix/private:repos.bzl", _msix_tools = "msix_tools")
load("//msix/private:sign.bzl", _msix_sign_attrs = "msix_sign_attrs")

msix_sign_attrs = _msix_sign_attrs
msix_tools = _msix_tools
