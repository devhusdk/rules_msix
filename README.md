# rules_msix

Bazel rules that package a Windows app as an MSIX and sign it.

**Status: not released yet.** The module is not in the Bazel Central Registry. Progress is tracked in
[rules_dx#19775](https://github.com/devhusdk/rules_dx/issues/19775).

## Set up

Add the module to `MODULE.bazel`. Until the first release, point it at a commit:

```starlark
bazel_dep(name = "devhus_rules_msix")
git_override(
    module_name = "devhus_rules_msix",
    commit = "<commit>",
    remote = "https://github.com/devhusdk/rules_msix.git",
)
```

### Accept Microsoft's terms

Packaging and signing run `makeappx.exe` and `signtool.exe` from the Windows SDK Build Tools. Microsoft
licenses them to you under the [Windows SDK License Terms](https://aka.ms/WinSDKLicenseURL). These rules
don't contain the tools and don't accept the terms for you.

Read the terms. If you accept them, add this to the `MODULE.bazel` of your root module:

```starlark
msix = use_extension("@devhus_rules_msix//msix:extensions.bzl", "msix")
msix.accept_license(terms_sha256 = "<sha256 of the terms>")
```

Until then nothing is downloaded from Microsoft, and building a package fails with an error that shows
these lines with the hash filled in. Only the root module can accept. When the terms change, a new version
of these rules has a new hash, and you accept again.

The terms also limit how you may share the tools. Check them before you put the tools in a remote cache or
a shared repository cache.

## Package an app

```starlark
load("@devhus_rules_msix//msix:defs.bzl", "msix_package", "msix_sign")

msix_package(
    name = "app",
    alias = "example.exe",
    binary = ":example",
    data = ["greeting.txt"],
    display_name = "Example",
    identity_name = "Example.App",
    logo = "logo.png",
    notice = ["LICENSE"],
    publisher = "CN=Example, O=Example",
    version = "1.2.3.0",
)

msix_sign(
    name = "app_sign",
    package = ":app",
)
```

`bazel build //:app` writes `app.msix`, which is unsigned, and `app.msix.identity.json`.

| Attribute | Meaning |
| --- | --- |
| `binary` | The `.exe` to package. DLLs in its runfiles go next to it. |
| `identity_name` | Package identity name: 3 to 50 letters, digits, dots or dashes. |
| `logo` | The PNG logo. |
| `notice` | License and notice files, placed under `licenses/`. At least one. |
| `publisher` | Distinguished name that starts with `CN=`. It must equal the subject of the signing certificate. |
| `version` | Four numbers from 0 to 65535, such as `1.2.3.0`. |
| `alias` | Optional command that starts the app, such as `example.exe`. |
| `application_id` | Optional application id in the manifest. Default `App`. |
| `data` | Optional resources, placed under `share/`. |
| `description`, `display_name`, `publisher_display_name` | Optional texts that Windows shows. |
| `libs` | Optional extra DLLs, placed next to the `.exe`. |
| `min_version`, `max_version_tested` | Optional Windows versions. Defaults `10.0.17763.0` and `10.0.26100.0`. |
| `platforms` | Optional platform to build for. See below. |

### Choose the platform

Without `platforms`, the package is built for the current target platform. To fix the architecture, define a
platform and pass its label. The rules take at most one, and they don't ship platforms of their own:

```starlark
platform(
    name = "windows_arm64",
    constraint_values = [
        "@platforms//cpu:aarch64",
        "@platforms//os:windows",
    ],
)

msix_package(
    name = "app_arm64",
    platforms = [":windows_arm64"],
    # The other attributes are the same as above.
)
```

This needs `bazel_dep(name = "platforms", version = "1.1.0")` and a compiler toolchain for that platform.

## Sign a package

`msix_sign` signs a copy of the package, so the build output stays unsigned. The certificate is not a
build input. While it signs, the target puts the certificate in your Windows user certificate store, and
then removes it unless it was already there:

```powershell
$env:MSIX_PFX_PASSWORD = "<password>"
bazel run //:app_sign -- -Pfx C:\keys\example.pfx -Out app-signed.msix -Timestamp http://timestamp.example.com
```

- `-Pfx` and `-Out` are required. Relative paths start at the directory you run `bazel` in.
- `-Timestamp` is optional. Without it, the signature stops being valid when the certificate expires.
- The certificate's subject must equal `publisher`.

| Exit code | Cause |
| --- | --- |
| 1 | `signtool.exe` or another step failed. |
| 2 | The arguments are wrong. |
| 3 | The certificate can't be used. |
| 4 | The timestamp failed. |

## Supported platforms

| | Supported |
| --- | --- |
| Bazel | 10 |
| Build machine | Windows on x86_64 or arm64 |
| Package | Windows on x86_64 or arm64 |

On Linux and macOS you can load and analyze a workspace that uses these rules, but packages can't be built
there. Bazel skips them in `//...`.

## Licence

Apache-2.0. This covers the rules, not Microsoft's tools.
