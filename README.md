# rules_msix

Bazel rules that package a Windows app as an MSIX and sign it.

**Status: not usable yet.** The rules are being moved here from
[rules_dx](https://github.com/devhusdk/rules_dx/tree/main/msix), which has the working version today.
Progress is tracked in [rules_dx#19775](https://github.com/devhusdk/rules_dx/issues/19775).

- Needs Bazel 10.
- The module name in the Bazel Central Registry will be `devhus_rules_msix`.

## Microsoft's tools

Packaging and signing run `makeappx.exe` and `signtool.exe` from the Windows SDK Build Tools.
Microsoft licenses them under the [Windows SDK terms](https://aka.ms/WinSDKLicenseURL). Nothing is
downloaded until the root module accepts those terms with `msix.accept_license`. Until then, building an
MSIX target fails with an error that shows the lines to add.

## Licence

Apache-2.0. This covers the rules, not Microsoft's tools.
