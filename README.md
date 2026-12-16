<div align="center">
  <img src="https://img.shields.io/badge/Status-Early_Development-red?style=for-the-badge" alt="Early Development">
</div>

---

### **⚠️ Notice: Early Development Phase**

This project is currently in its **infant stages**, so we are keeping things "in-house" for now while we find our footing.

- **No External PRs:** We aren't accepting outside contributions just yet.
- **Coming Soon:** We plan to open the gates to the community once the foundation is solid.

**Stay tuned—we'd love your help later!**

---

# QCC Compiler

The structure of the project follows that of standard MLIR compilers.
The root directory is `mlir`, which contains all the source code.
The tool that is generated is called `qcc-opt`.

---

## Getting Started

### Option 1: Dev Container (Recommended)

The easiest way to get started is via the provided [devcontainer](https://containers.dev), which automatically installs all dependencies including LLVM/MLIR.
This requires [docker](https://www.docker.com/) to be installed on the host.
Various IDEs support the standard, e.g.:

- vscode: via [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension.
- jetbrains IDEs: See e.g. [here](https://www.jetbrains.com/help/idea/connect-to-devcontainer.html).

There is also a [dev container cli](https://github.com/devcontainers/cli) which can be used alongside IDE integrations.

For advanced users: put your own local `devcontainer.json` under `.devcontainer/local/` (gitignored).
IDEs and the cli should provide you with a way to choose which config you want to use.

### Option 2: Manual Setup

If you prefer to build outside the container, you need LLVM/MLIR version >= [VERSION_USED_BY_DEVCONTAINER_IMAGE](.devcontainer/Dockerfile) installed.

We also recommend to [install](https://docs.astral.sh/uv/getting-started/installation/) `uv`.

---

## Coding agents

Project-wide guidance for AI coding agents lives in [AGENTS.md](AGENTS.md).
See [agents.md](https://agents.md).
Developers may keep their own personal, tool-specific customization files
(e.g. `CLAUDE.md`); these are gitignored and not part of the project.

We try to keep the file lean and focussed on the essentials.
Some studies suggest that too much context degrades agent performance.

---

## Building

If you are using a devcontainer, configure the project like so:

```shell
 cmake --preset dev
 # You can also override variables, here an example for the case if the lit tool (testing) is not found:
 cmake --preset dev -DLLVM_EXTERNAL_LIT=$(which lit)
```

This uses [cmake presets](https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html).
You might want to create your own `CMakeUserPresets.json` (it is under gitignore).
On the other hand, if you manually installed LLVM and MLIR, run:

```shell
cmake -S . -B build/dev -G Ninja \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DMLIR_DIR=path/to/mlir/installation/dir \
  -DLLVM_DIR=/path/to/llvm/installation/dir \
  -DLLVM_EXTERNAL_LIT=$(which lit)
```

Then build the project like so:

```shell
# With presets:
cmake --build --preset dev
# Or if you do not like presets:
cmake --build build/dev
```

> [!NOTE]
>
> If you are not using a single-config generator (such as when using MSVC on Windows), you need to specify the build configuration explicitly for the build command:

### Post build verification

To make sure that the build procedure worked correctly, run the following:

```shell
./build/dev/bin/qcc mlir/test/tools/qcc/qrisp-integration/qir/bell_state.mlir
```

and it should output a QIR program (LLVM IR).

### Support for Quantum ISAs

By default `qcc` is built with support for QIR _only_. Support for a proper
Quantum ISA (QISA) as `--target` can be accomplished by setting the cmake option
`QCC_ENABLE_HISEPQ=ON` (for HiSEP-Q in this case). This however needs a patched
LLVM. So in order to work with that you should be willing to build LLVM from
source. Details on what to do exactly can be found in
[third-party/llvm/](./third-party/llvm/README.md). Testing such a build also
requires `ld.lld` and the HiSEP-Q simulator, see
[mlir/lib/Target/HiSEPQ/](./mlir/lib/Target/HiSEPQ/README.md#simulating-with-sim_hisepq).

### Importing superconducting devices from QDMI

The import of superconducting devices from [QDMI](https://github.com/Munich-Quantum-Software-Stack/QDMI) is built
with the cmake option `QCC_ENABLE_QDMI=ON`. It needs QDMI 1.4's headers and CMake package, found through `qdmi_DIR`.
The dev container has them, and the `dev-qdmi` preset turns the option on:

```shell
cmake --preset dev-qdmi
cmake --build build/dev-qdmi --target check-qcc
```

Outside the dev container, install QDMI as the dev container's [Dockerfile](./.devcontainer/Dockerfile) does and set
`qdmi_DIR` to `<prefix>/share/cmake/qdmi`. The tests import mock devices, so no QDMI driver is needed.

---

## Testing

Run the tests like so:

```shell
# Rebuilds and runs all tests:
cmake --build build/dev --target check-qcc

# Run specific tests (filters by filename):
lit build/dev/mlir/test/ -v --filter "convert"
```

Besides the lit tests in `mlir/test/` there are a few [GoogleTest](https://google.github.io/googletest/) unit tests in `mlir/unittests/`.
`check-qcc` builds and runs them too; lit sees each test binary as a test:

```shell
# Run only the unit tests, or the ones of one binary:
lit build/dev/mlir/test/Unit -v
lit build/dev/mlir/test/ -v --filter "QCCDialectUtilsTests"

# Run a test binary directly, e.g. to select single tests:
cmake --build build/dev --target QCCUnitTests
build/dev/mlir/unittests/Dialect/Utils/QCCDialectUtilsTests --gtest_filter="RotationUtilsTest.*"
```

The unit tests need LLVM's gtest library (`llvm_gtest`).
LLVM build trees provide it, LLVM installs only if LLVM was configured with `-DLLVM_INSTALL_GTEST=ON`.
Otherwise the unit tests are skipped with a CMake warning (see the `QCC_INCLUDE_UNITTESTS` option).

Configuring with `-DQCC_INCLUDE_TESTS=OFF` leaves out all tests, the unit tests included. Tools like `qcc-opt` then also
leave out the `test` dialect (`mlir/test/lib/`).

---

## Docs

Build docs like so:

```shell
# Just the markdown files:
cmake --build build/dev/ --target qcc-doc
# For the html (open with browser at generated index.html). Needs hugo (e.g. apt install hugo on ubuntu).
cmake --build build/dev/ --target qcc-doc-html
```

---

## Releases

Prebuilt archives for Linux are on the [releases page](https://github.com/FullStaQD/qcc/releases). The README inside
each archive ([`utils/release/archive-readme.md`](utils/release/archive-readme.md)) explains how to install them.
Maintainers: see [how to release](docs/how-to-release.md).

---

## Language server

If you use VSCode and would like to enable the custom MLIR LSP server including quantum dialects, add this line to your
settings:

```
"mlir.server_path": "build/dev/bin/qcc-lsp-server"
```

---

## License

QCC is licensed under the Apache License v2.0 with LLVM Exceptions; see
[`LICENSE.txt`](LICENSE.txt).

Third-party components live under `third-party/`, and each subdirectory's
`README.md` records its provenance and license if relevant. When a component is
distributed under a different license, its full text is shipped alongside it —
for example [`third-party/qrisp/`](third-party/qrisp/) (EPL-2.0).

### License headers

The license headers in this repository are managed using the [`license-eye`](https://github.com/apache/skywalking-eyes) tool.

```shell
# Install (for the right version see the CI):
apt-get install golang-go # on ubuntu
GOPATH=/usr/local go install github.com/apache/skywalking-eyes/cmd/license-eye@v0.8.0

# Basic usage:
license-eye header check
license-eye header fix
```

The license headers are checked by a GitHub Actions workflow.
If the workflow fails in a PR, run the command above.
Alternatively, copy the license header from another file.
