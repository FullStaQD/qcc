FROM mcr.microsoft.com/devcontainers/base:ubuntu26.04

# Installs the basic underlying framework
RUN apt-get -y update && \
  apt-get install -y --no-install-recommends clang clang-tools clangd lld curl ca-certificates zstd git gcc g++

# Copy uv and uvx binaries from the official image and make them accessible to all users
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /usr/local/bin/

# Store tool binaries and environments in system-wide locations
ENV UV_TOOL_BIN_DIR=/usr/local/bin
ENV UV_TOOL_DIR=/opt/uv/tools

# Install the latest versions of cmake, ninja, lit, and prek as tools
RUN uv tool install cmake && \
  uv tool install ninja && \
  uv tool install lit && \
  uv tool install prek && \
  uv tool install qirrunner

# Downloads and installs a prebuilt LLVM/MLIR toolchain for the current OS and architecture. Uses `zstd`.
RUN curl -LsSf https://github.com/munich-quantum-software/setup-mlir/releases/latest/download/setup-mlir.sh \
  | bash -s -- -v 23.1.0 -p /opt/llvm

# Installs QDMI's headers and CMake package, for the optional QDMI device import (`QCC_ENABLE_QDMI`). Tests, examples,
# templates and docs are off, so nothing else is downloaded.
ARG QDMI_VERSION=1.4.0
RUN curl -LsSf "https://github.com/Munich-Quantum-Software-Stack/QDMI/archive/refs/tags/v${QDMI_VERSION}.tar.gz" \
  | tar -xz -C /tmp && \
  cmake -S "/tmp/QDMI-${QDMI_VERSION}" -B /tmp/qdmi-build -G Ninja -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_QDMI_TESTS=OFF -DBUILD_QDMI_EXAMPLES=OFF -DBUILD_QDMI_TEMPLATES=OFF -DBUILD_QDMI_DOCS=OFF && \
  cmake --install /tmp/qdmi-build --prefix /opt/qdmi && \
  rm -rf "/tmp/QDMI-${QDMI_VERSION}" /tmp/qdmi-build
