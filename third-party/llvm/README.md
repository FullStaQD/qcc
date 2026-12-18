# LLVM Dependency

## QISA Support

The file `base.rev` pins the exact revision of llvm we depend on.

Conceptually backends for QISA support (like HiSEP-Q) belong into this repo.
Unfortunately developing an LLVM backend requires us to do it inside the LLVM
repository. We do this in [our own llvm
fork](https://github.com/FullStaQD/llvm-project). From there we generate patches
for LLVM which are hosted in the sub-directory `patches/qisa/`.

The simplest way to get a patched LLVM is to install a [prebuilt one](#prebuilt-llvm). You can also [build it
yourself](#build-llvm-from-source).

## Prebuilt LLVM

[FullStaQD/llvm-build](https://github.com/FullStaQD/llvm-build) builds LLVM with our patches and presets for Linux and
macOS, each in two variants: `assertions` (LLVM with assertions) and `release` (without). `prebuilt.pin` pins the
release that `qcc` uses. To install it:

```shell
# Make sure you understand what the script is doing:
./utils/provision-llvm-prebuilt --help

./utils/provision-llvm-prebuilt --variant assertions --prefix /path/to/qcc-llvm-assertions
```

Then configure `qcc` with `-DMLIR_DIR=/path/to/qcc-llvm-assertions/lib/cmake/mlir`. LLVM doesn't install `llvm-lit`
(testing); install it for example via `uv tool install lit`.

The script never deletes anything, so it only installs into a directory that doesn't exist yet or is empty. When a new
pin comes in (e.g. with `git pull`), the next configure of `qcc` warns and shows how to replace your install.

## Build LLVM from source

We provide a script that pulls LLVM, checks it out at the relevant commit and applies patches. The benefit of building
it yourself is that you are free to choose any sensible cmake configuration.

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

## Updating LLVM

Every change of the LLVM _inputs_ in this directory (`base.rev`, the patches or `llvm-cmake-presets.json`) needs a new
[prebuilt LLVM](#prebuilt-llvm). `prebuilt.pin` records the input hash of its release (see `utils/llvm-input-hash`).
Until the pin is updated, it is stale and `utils/provision-llvm-prebuilt` refuses to run, and with it the CI jobs that
use it. To update it:

1. Open a PR with the changed inputs, plus any changes the new LLVM needs in `qcc`.
2. Build a release from the PR's head commit with the workflow in
   [FullStaQD/llvm-build](https://github.com/FullStaQD/llvm-build), which needs write access there. It takes two to
   three hours:

   ```shell
   # After pushing the PR's head commit:
   gh workflow run build.yml -R FullStaQD/llvm-build -f qcc-commit=$(git rev-parse HEAD) -f publish=true
   ```

   Without `-f publish=true` the archives only become artifacts of the workflow run.

3. Download the pin of the new release into the PR and check it locally by installing it into a new directory. The
   summary of the workflow run names the new tag:

   ```shell
   TAG=<tag of the new release>
   curl -fsSLo third-party/llvm/prebuilt.pin \
     https://github.com/FullStaQD/llvm-build/releases/download/$TAG/$TAG.pin
   ./utils/provision-llvm-prebuilt --prefix /path/to/new/qcc-llvm-assertions
   ```

4. Once CI passes, the PR can merge.

If the inputs change again before the PR merges, repeat steps 2 and 3. Don't edit the pin by hand.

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
