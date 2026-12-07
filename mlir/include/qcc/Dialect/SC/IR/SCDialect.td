// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_SC_IR_SCDIALECT_TD_
#define INCLUDE_QCC_DIALECT_SC_IR_SCDIALECT_TD_

include "mlir/IR/DialectBase.td"
include "mlir/IR/AttrTypeBase.td"

//===----------------------------------------------------------------------===//
// SC dialect
//===----------------------------------------------------------------------===//

def SC_Dialect : Dialect {
    let summary = "Superconducting devices: what the chip is and how well it performs today.";
    let description = [{
        The `sc` dialect describes a superconducting quantum chip with the attribute `#sc.device`, which the module
        carries as `qcc.device`. It has no operations: programs for a superconducting chip use the gates of `qref`,
        `qcirc` or `qvec`, and the device lists which of these gate kinds are native.

        A device has two parts:

        - The **architecture** (`#sc.architecture`): what the chip is. It changes only with new hardware: the number
          of qubits and the inactive ones, the native single-qubit gates, the native two-qubit gates with the directed
          qubit pairs they act on, and nominal durations.
        - The **calibration** (`#sc.calibration`, optional): how well the chip performs. It changes with every
          calibration run: T1, T2*, T2 echo and readout fidelity per qubit, fidelity and duration per gate and
          location, the calibration's identifier and timestamp, and free numbers for anything else a vendor publishes.

        Conventions:

        - Qubits are numbered 0 to n-1, the hardware's qubit index. Inactive qubits keep their index.
        - Times are in nanoseconds; every time field ends in `_ns`. Fidelities are fractions in [0, 1].
        - Every published T2 has its own field: T2* (`t2_star_ns`, Ramsey) and T2 echo (`t2_echo_ns`, Hahn echo).
        - Timestamps are ISO 8601 strings.
        - A two-qubit pair `[a, b]` means the gate with `a` as its first operand (control `a`, target `b` for `cx`). A
          gate works in a direction only if it is listed in that direction, so a gate that works both ways, such as
          `cz`, lists both. Two qubits are coupled when some two-qubit gate is listed on them, in either direction;
          pairs that touch an inactive qubit are ignored.
        - Any figure, any calibration entry and the whole calibration may be missing.

        Passes read the device through the `SCDevice` C++ class rather than through the attributes.

        Example:
        ```mlir
        #arch = #sc.architecture<num_qubits = 3, inactive = [2],
          single = [#sc.single<sx, duration_ns = 40.0>],
          pair = [#sc.pair<cz, duration_ns = 60.0, pairs = [[0, 1], [1, 0], [1, 2], [2, 1]]>],
          measure_ns = 1500.0>
        #cal = #sc.calibration<id = "run-17", timestamp = "2026-11-10T05:42:17Z",
          qubits = [#sc.qubit_cal<0, t1_ns = 41200.0, t2_echo_ns = 38800.0, readout_fidelity = 0.962>],
          pair = [#sc.pair_cal<cz, [0, 1], fidelity = 0.9912, duration_ns = 56.0>]>
        module attributes {qcc.device = #sc.device<name = "toy", architecture = #arch, calibration = #cal>} {}
        ```
    }];

    let name = "sc";
    let cppNamespace = "::qcc::sc";

    let useDefaultAttributePrinterParser = 1;

    let extraClassDeclaration = [{
        /// Registers the dialect's attributes (implemented next to the attribute definitions).
        void registerAttributes();
    }];
}

#endif // INCLUDE_QCC_DIALECT_SC_IR_SCDIALECT_TD_
