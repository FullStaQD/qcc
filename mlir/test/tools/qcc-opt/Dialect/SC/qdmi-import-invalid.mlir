// REQUIRES: qdmi
// Devices the QDMI import rejects: one mock device each (see mlir/test/lib/Dialect/SC/MockQDMI.cpp), imported into
// an empty module.
// RUN: split-file %s %t
// RUN: qcc-opt %t/zoned.mlir --test-sc-qdmi-import=device=zoned --verify-diagnostics
// RUN: qcc-opt %t/zoned-op.mlir --test-sc-qdmi-import=device=zoned-op --verify-diagnostics
// RUN: qcc-opt %t/partial.mlir --test-sc-qdmi-import=device=partial --verify-diagnostics
// RUN: qcc-opt %t/mismatch.mlir --test-sc-qdmi-import=device=mismatch --verify-diagnostics
// RUN: qcc-opt %t/bad-unit.mlir --test-sc-qdmi-import=device=bad-unit --verify-diagnostics
// RUN: qcc-opt %t/no-unit.mlir --test-sc-qdmi-import=device=no-unit --verify-diagnostics
// RUN: qcc-opt %t/bad-fidelity.mlir --test-sc-qdmi-import=device=bad-fidelity --verify-diagnostics

//--- zoned.mlir
// A zone site, as neutral-atom devices have.
// expected-error @below {{QDMI import of 'mock-zoned': the device has zone sites, as neutral-atom devices do}}
module {}

//--- zoned-op.mlir
// A zoned operation, as neutral-atom devices have.
// expected-error @below {{QDMI import of 'mock-zoned-op': operation 'sx' is zoned, as on neutral-atom devices}}
module {}

//--- partial.mlir
// A single-qubit gate on only some qubits, which the device cannot describe.
// expected-error @below {{QDMI import of 'mock-partial': single-qubit gate 'sx' is not available on qubit 1}}
module {}

//--- mismatch.mlir
// A coupler without a two-qubit operation.
// expected-error @below {{QDMI import of 'mock-mismatch': the coupling map couples qubits 1 and 2, but no two-qubit operation acts on them}}
module {}

//--- bad-unit.mlir
// A duration unit that is not a unit of time.
// expected-error @below {{QDMI import of 'mock-bad-unit': duration unit 'm' is not a unit of time (s, ms, us, ns, ps)}}
module {}

//--- no-unit.mlir
// Durations without a duration unit.
// expected-error @below {{QDMI import of 'mock-no-unit': the device reports the duration of 'sx' but no duration unit}}
module {}

//--- bad-fidelity.mlir
// What the #sc.device verifier rejects is an import error with the verifier's message.
// expected-error @below {{QDMI import of 'mock-bad-fidelity': fidelity of 'cz' on [0, 1] must lie in [0, 1], got 1.5}}
module {}
