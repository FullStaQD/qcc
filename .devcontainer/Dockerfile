FROM mcr.microsoft.com/devcontainers/base:ubuntu26.04

# Installs the basic underlying framework
RUN apt-get -y update && \
  apt-get install -y --no-install-recommends clang clang-tools clangd lld curl ca-certificates xz-utils git gcc g++

# Installs our prebuilt LLVM/MLIR that third-party/llvm/prebuilt.pin pins.
COPY utils/provision-llvm-prebuilt \
     utils/llvm-input-hash \
     /tmp/qcc/utils/
COPY third-party/llvm/base.rev \
     third-party/llvm/llvm-cmake-presets.json \
     third-party/llvm/prebuilt.pin \
     /tmp/qcc/third-party/llvm/
COPY third-party/llvm/patches/qisa/ \
     /tmp/qcc/third-party/llvm/patches/qisa/
RUN /tmp/qcc/utils/provision-llvm-prebuilt --variant assertions --prefix /opt/llvm && \
  rm -rf /tmp/qcc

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
