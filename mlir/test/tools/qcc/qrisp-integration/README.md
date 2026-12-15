# Integration Tests with Qrisp

End-to-end tests that start from a [Qrisp](https://qrisp.eu/) program: the program is converted to MLIR in the `jasp`
dialect (or, in `openqasm-magic/`, to OpenQASM 3) once, checked in, and compiled by `qcc` in the test. Where a
simulator is available the compiled program is also run.

| Folder            | Input      | Compiled for                              | Simulator               |
| ----------------- | ---------- | ----------------------------------------- | ----------------------- |
| `qir/`            | `jasp`     | QIR                                       | `qir-runner`            |
| `hisepq/`         | `jasp`     | HiSEP-Q QISA (`--target=hisepq`)          | `sim_hisepq`, see below |
| `magic/`          | `jasp`     | a MAGIC device (`--quantum-device=magic`) | `magic-runner`          |
| `openqasm-magic/` | OpenQASM 3 | a MAGIC device (`--quantum-device=magic`) | `magic-runner`          |

Each test consists of the Qrisp source `<name>.py` and the test `<name>.mlir` (or `<name>.qasm`) generated from it.

---

## Generating a test case

Generate MLIR in the `jasp` dialect:

```bash
mlir/utils/generate_qrisp_mlir.py my_program.py > my_program.mlir
# Alternatively replace corresponding content in existing mlir file.
```

The script installs Qrisp on the fly (it needs `uv`). Add or update the `RUN` lines and `FileCheck` directives as
usual. See existing tests for inspiration.

For `openqasm-magic/`, generate OpenQASM 3 instead:

```bash
mlir/utils/generate_qrisp_qasm.py my_program.py > my_program.qasm
```

## Notes on Qrisp programs

Qrisp programs used to generate test cases should contain a single function definition. For example:

```python
from qrisp import QuantumVariable, h, cx, measure

def bell():
    qv = QuantumVariable(2)
    h(qv[0])
    cx(qv[0], qv[1])
    mes0 = measure(qv[0])
    mes1 = measure(qv[1])
    return
```

Do not use `jrange` or `with control(classical condition)`. Instead use `q_cond` or `q_fori_loop`.

### Additional rules for `magic/`

A MAGIC program is a fixed sequence of gates followed by the measurement of all ions. So a program for `magic/`

- ends with a single `measure(qv)` and returns its result,
- has no control flow that depends on a measurement or is only known at run time, and no reset,
- should have a (nearly) deterministic outcome, so that the simulation can be checked.

The tests simulate the compiled program with `mlir/utils/magic-runner` (see its `--help`).

### Additional rules for `openqasm-magic/`

These programs use Qrisp's static mode.
The function returns the `QuantumVariable` to measure instead of measuring it. The script calls `get_measurement` on
it.

Except for the measurements, the rules for `magic` apply.

### Notes for `hisepq/`

These tests run only in builds with the HiSEP-Q target and check the generated instructions. Tests in `target-hisepq/`
can also run these programs on the testbench `sim_hisepq`, like `simulate-repetition-code.mlir` does. How that works is
described in [the HiSEP-Q docs](../../../../lib/Target/HiSEPQ/README.md#simulating-with-sim_hisepq).

## Performance considerations for simulation

It is important that our test suite runs fast. Most tests run within a few
milliseconds. Longer running tests have to be justified. Some tests use
`qir-runner` or `magic-runner` to simulate the compiled program which can
potentially take very long. Hence keep your programs minimal and verify the
runtime.
