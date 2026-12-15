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

We provide a recommended LLVM build configuration in `llvm-cmake-presets.json` which is also used by CI.
`provision-llvm` copies it to the self-ignoring directory `.qcc/` in the LLVM checkout. With CMake 4.4 or newer you can
use it directly:

```shell
cd /path/to/llvm-project-patched
cmake --presets-file .qcc/llvm-cmake-presets.json --preset qcc-llvm-assertions -S llvm
cmake --build build/qcc-llvm-assertions
```

Otherwise, or if you need more control, include it from your own `llvm/CMakeUserPresets.json` and inherit from it:

```json
{
  "version": 6,
  "include": ["../.qcc/llvm-cmake-presets.json"],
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

Finally point `qcc` at this build (`LLVM_DIR` and `MLIR_DIR`). An install works too: the presets also install the test
tools like `FileCheck` and the gtest library, which `qcc`'s tests need.

## Developing QISA backends

As already pointed out development happens in our dedicated fork of LLVM. Once
you are done over there you have to update the patches over here like so:

```shell
# Open a PR, then do:
rm third-party/llvm/patches/qisa/*.patch # always remove the old ones
BASE_REV=$(cat third-party/llvm/base.rev)
git -C /path/to/llvm-fork format-patch $BASE_REV..fullstaqd-qisa \
  -o /path/to/qcc/third-party/llvm/patches/qisa -- . ':!.github'
```

The pathspec `':!.github'` leaves out the fork's own CI, which is not part of our patches to LLVM.

## Workflows on the fork

The fork contains all of LLVM's GitHub workflows. We disable them since they are meant for upstream LLVM; the fork only
runs its own `qcc-test.yml`, which tests our patches. GitHub enables new workflow files right away, so check the list
whenever the fork gets new upstream commits (e.g. when updating `base.rev`) and disable every new one:

```shell
# All workflows, including the disabled ones (LLVM has more than the default limit of 50):
gh workflow list -R FullStaQD/llvm-project --all --limit 1000

# Only the enabled ones:
gh workflow list -R FullStaQD/llvm-project --limit 1000

# Disable a workflow, one at a time:
gh workflow disable gha-codeql.yml -R FullStaQD/llvm-project
```

`Dependency Graph` shows up as enabled as well. It is not one of LLVM's workflows but part of GitHub's dependency graph
feature, so leave it alone.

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
