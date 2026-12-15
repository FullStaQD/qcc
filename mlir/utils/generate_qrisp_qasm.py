#!/usr/bin/env -S uv run --script --quiet

#  ===----------------------------------------------------------------------===//
#
#  Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
#  Exceptions.
#  See <repo-root>/LICENSE.txt for license information.
#  SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
#  ===----------------------------------------------------------------------===//

# /// script
# dependencies = [
#   "qrisp==0.9.6",
# ]
# ///

"""
Generate OpenQASM 3 from a Qrisp source file written for Qrisp's static (non-jasp) mode.

Usage::

    ./generate_qrisp_qasm.py <path-to-qrisp-file>

The Qrisp file should contain a single function (besides imports) that
returns the ``QuantumVariable`` to measure. The script calls
``get_measurement`` on it with a backend that only records the circuit it is
given, and prints that circuit as OpenQASM 3, prefixed with a comment
recording the installed Qrisp version. This is the circuit a Qrisp hardware
backend receives: compiled by Qrisp, with the measurements appended at the end.
"""

import importlib.util
import inspect
import io
import subprocess
import sys
from contextlib import redirect_stdout

from qrisp import QuantumVariable


def _load_module_from_path(path: str):
    """Load a Python source file as a module."""
    spec = importlib.util.spec_from_file_location("qrisp_source", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Could not load module from path: {path}")
    module = importlib.util.module_from_spec(spec)
    with redirect_stdout(io.StringIO()):
        spec.loader.exec_module(module)
    return module


def _find_qrisp_function(module):
    """Find the single user-defined function in module."""
    candidates = [
        obj for name, obj in vars(module).items()
        if inspect.isfunction(obj)
        and not name.startswith("__")
        and getattr(obj, "__module__", None) == module.__name__
    ]

    if len(candidates) != 1:
        raise RuntimeError(
            "The file should contain a single function to convert."
        )
    return candidates[0]


class _CapturingBackend:
    """A Qrisp backend that records the circuits it is asked to run."""

    def __init__(self):
        self.circuits = []

    def run(self, qc, shots=None):
        self.circuits.append(qc.copy())
        # A plain dict is accepted as the result of a (legacy) backend.
        return {"0": 1}


def _get_qrisp_version() -> str:
    """Return the installed Qrisp version as reported by ``uv pip freeze``."""
    try:
        result = subprocess.run(
            ["uv", "pip", "freeze"],
            check=True,
            capture_output=True,
            text=True,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return "unknown"

    for line in result.stdout.splitlines():
        stripped = line.strip()
        if stripped.startswith("qrisp==") or stripped.startswith("qrisp @"):
            return stripped[7:]
    return "unknown"


def main(argv):
    if len(argv) != 2:
        print(
            f"Usage: {argv[0]} <path-to-qrisp-file>",
            file=sys.stderr,
        )
        return 1

    path = argv[1]
    source_module = _load_module_from_path(path)
    qrisp_function = _find_qrisp_function(source_module)
    qrisp_version = _get_qrisp_version()

    with redirect_stdout(io.StringIO()):
        result = qrisp_function()
    if not isinstance(result, QuantumVariable):
        raise RuntimeError(
            "The function should return the QuantumVariable to measure, "
            f"but returned {type(result).__name__}."
        )

    backend = _CapturingBackend()
    result.get_measurement(backend=backend)
    if len(backend.circuits) != 1:
        raise RuntimeError(
            f"Expected Qrisp to run one circuit, but it ran {len(backend.circuits)}."
        )

    print(
        f"// GENERATED FROM QRISP VERSION {qrisp_version}\n\n"
        f"{backend.circuits[0].to_qasm3()}",
        end="",
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
