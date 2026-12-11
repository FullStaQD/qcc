# LLVM Dependency

## QISA Support

The file `base.rev` pins the exact revision of llvm we depend on.

Conceptually backends for QISA support (like HiSEP-Q) belong into this repo.
Unfortunately developing an LLVM backend requires us to do it inside the LLVM
repository. We do this in [our own llvm
fork](https://github.com/FullStaQD/llvm-project). From there we generate patches
for LLVM which are hosted in the sub-directory `patches/qisa/`.

The simplest way to get a patched version of LLVM is to use the provided script:

```shell
# Make sure you understand what the script is doing:
cd <repo-root>
./utils/provision-llvm --help

# clone and patch LLVM
./utils/provision-llvm /path/where/to/put/llvm-project-patched
```

Now configure and build LLVM with the CMake presets in `llvm-cmake-presets.json`:

- `qcc-llvm-assertions`: a release build with assertions, e.g. for qcc development and CI.
- `qcc-llvm-release`: the same without assertions, e.g. for qcc releases.

With CMake 4.4 or newer you can use our presets directly:

```shell
cd /path/to/llvm-project-patched
cmake --presets-file /path/to/qcc/third-party/llvm/llvm-cmake-presets.json \
  --preset qcc-llvm-assertions -S llvm
cmake --build build/qcc-llvm-assertions
```

Otherwise or if you need more control create your own `llvm/CMakeUserPresets.json` in the LLVM checkout and inherit from
our provided presets file:

```json
{
  "version": 6,
  "include": ["/path/to/qcc/third-party/llvm/llvm-cmake-presets.json"],
  "configurePresets": [
    {
      "name": "my-llvm",
      "inherits": "qcc-llvm-assertions",
      "cacheVariables": { "CMAKE_BUILD_TYPE": "RelWithDebInfo" }
    }
  ]
}
```

```shell
cd /path/to/llvm-project-patched
cmake -S llvm --preset my-llvm
cmake --build build/my-llvm # takes a while
```

Finally make sure to use this build when building `qcc` (set `LLVM_DIR` and `MLIR_DIR` appropriately). If you use the
install instead of the build tree, `LLVM_INSTALL_UTILS` and `LLVM_INSTALL_GTEST` make sure it contains the tools like
`FileCheck` and the gtest library that `qcc`'s tests need.

## Developing QISA backends

As already pointed out development happens in our dedicated fork of LLVM. Once
you are done over there you have to update the patches over here like so:

```shell
# Open a PR, then do:
rm third-party/llvm/patches/qisa/*.patch # always remove the old ones
BASE_REV=$(cat third-party/llvm/base.rev)
git -C /path/to/llvm-fork format-patch $BASE_REV..fullstaqd-qisa \
  -o /path/to/qcc/third-party/llvm/patches/qisa
```

## License

`LICENSE.TXT` is LLVM's license at the revision in `base.rev`. Update it together with `base.rev`:

```shell
BASE_REV=$(cat third-party/llvm/base.rev)
git -C /path/to/llvm-project show $BASE_REV:llvm/LICENSE.TXT \
  > third-party/llvm/LICENSE.TXT
```

## Dialect Registration

`qcc::registerAllDialects` (`mlir/lib/RegisterAllDialects.cpp`) registers only the upstream dialects we use, together
with the external models that upstream's `mlir::registerAllDialects` registers for them. A missing model can cost
optimizations or even produce wrong code (for example: without the view-flow model of `arith.select`,
`promote-buffers-to-stack` moves buffers that escape through a select onto the stack). So whenever you update
`base.rev`, check upstream's list for new models of these dialects and copy them over:

```shell
OLD_REV=<base.rev before the update>
NEW_REV=$(cat third-party/llvm/base.rev)
git -C /path/to/llvm-project diff $OLD_REV $NEW_REV \
  -- mlir/lib/RegisterAllDialects.cpp
```
