# qcc

qcc compiles quantum programs from [Qrisp](https://qrisp.eu) to [QIR](https://www.qir-alliance.org) and to native code
for [HiSEP-Q](https://github.com/caps-tum/HiSEP-Q-2.0). It is part of the FullStaQD project. Source code and issues:
<https://github.com/FullStaQD/qcc>.

**This is an alpha release.** The command line and archive layout are not stable and may change in any release. Pin the
exact version and the SHA-256 of the archive.

## Requirements

- Linux with glibc 2.28 or newer (RHEL/AlmaLinux/Rocky 8+, Debian 10+, Ubuntu 20.04+, Fedora 29+) on x86_64 or aarch64.
- Or macOS 15 or newer on Apple silicon (arm64).
- For HiSEP-Q only: a RISC-V capable linker such as `ld.lld`. The archive does not include one.

On Windows, use WSL2. On other platforms, build qcc from source.

## Install

Download the archive for your platform (`<platform>` is `linux-x86_64`, `linux-aarch64` or `macos-arm64`) and
`SHA256SUMS` from the release page, check the archive, unpack it anywhere, and make sure that qcc runs:

```sh
sha256sum -c SHA256SUMS --ignore-missing  # on macOS: shasum -a 256 -c SHA256SUMS --ignore-missing
tar -xzf qcc-<version>-<platform>.tar.gz
qcc-<version>-<platform>/bin/qcc --version
```

The macOS binaries are not notarized by Apple. If a browser (or another app that marks its downloads as quarantined)
downloaded the archive, macOS blocks them. Downloads with `curl` or `gh release download` are not affected. If macOS
blocks qcc, remove the mark from everything in the unpacked directory:

```sh
xattr -dr com.apple.quarantine qcc-<version>-macos-arm64
```

Optionally check that GitHub Actions built the archive from the qcc repository (needs the GitHub CLI):

```sh
gh attestation verify qcc-<version>-<platform>.tar.gz --repo FullStaQD/qcc
```

The download URL `https://github.com/FullStaQD/qcc/releases/download/v<version>/qcc-<version>-<platform>.tar.gz` and
the path `qcc-<version>-<platform>/bin/qcc` inside the archive stay stable (or we announce changes), hence scripts can
rely on them.

## Reporting problems

Open an issue at <https://github.com/FullStaQD/qcc/issues> with the output of `qcc --version`, the full command, and
the input file.

## License

qcc is licensed under the Apache License v2.0 with LLVM Exceptions, see `LICENSE.txt` and `NOTICE.txt`. The binaries
contain third-party code under their own licenses, see `third-party/`.
