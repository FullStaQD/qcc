// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//

#ifndef INCLUDE_QCC_DIALECT_SC_IR_SCATTRS_TD_
#define INCLUDE_QCC_DIALECT_SC_IR_SCATTRS_TD_

include "qcc/Dialect/SC/IR/SCDialect.td"
include "qcc/Dialect/Qcc/IR/QccInterfaces.td"

include "mlir/IR/AttrTypeBase.td"

//===----------------------------------------------------------------------===//
// Parameters
//===----------------------------------------------------------------------===//

// The parsers and printers named here are defined in `SCAttrs.cpp`, before the generated code.

// An optional real number (a time in ns, a fidelity, ...), written as a decimal or an integer literal. Printed in its
// shortest form that reads back exactly, always with a decimal point: `40` prints as `40.0`, `0.9912` as `0.9912`.
class SC_NumberParameter<string desc>
    : AttrOrTypeParameter<"::qcc::sc::OptionalNumber", desc, "std::optional<double>"> {
  let defaultValue = "::qcc::sc::OptionalNumber()";
  let comparator = "::qcc::sc::OptionalNumber($_lhs) == ::qcc::sc::OptionalNumber($_rhs)";
  let parser = "parseNumber($_parser)";
  let printer = "$_printer << ::qcc::sc::formatNumber(*$_self)";
}

// An optional duration in ticks of the architecture's `time_unit_ns`: an integer.
class SC_DurationParameter<string desc> : OptionalParameter<"std::optional<::qcc::sc::Ticks>", desc> {
  let parser = "::mlir::FieldParser<::qcc::sc::Ticks>::parse($_parser)";
  let printer = "$_printer << *$_self";
}

// Figures by name beyond the named fields, `{leakage = 0.0021, ...}`: a dictionary of `f64` float attributes.
def SC_MetricsParameter : OptionalParameter<"::mlir::DictionaryAttr", "figures by name, as f64 float attributes"> {
  let parser = "parseMetrics($_parser)";
  let printer = "printMetrics($_printer, $_self)";
}

// One directed qubit pair, `[a, b]`.
class SC_QubitPairParameter<string desc> : AttrOrTypeParameter<"::qcc::sc::QubitPair", desc> {
  let parser = "parseQubitPair($_parser)";
  let printer = "printQubitPair($_printer, $_self)";
}

// Directed qubit pairs, `[[a, b], [c, d], ...]`.
class SC_QubitPairsParameter<string desc> : ArrayRefParameter<"::qcc::sc::QubitPair", desc> {
  let parser = "parseQubitPairs($_parser)";
  let printer = "printQubitPairs($_printer, $_self)";
}

// An optional array, `[a, b, c]`, empty by default. The elements are printed in full (`#sc.single<...>`, not
// `<...>`), so that a device file prints back as it is written.
class SC_ArrayParameter<string element, string desc> : OptionalArrayRefParameter<element, desc> {
  let parser = "::qcc::detail::parseArray<" # element # ">($_parser)";
  let printer = "::qcc::detail::printArray</*Qualified=*/true>($_printer, $_self)";
}

//===----------------------------------------------------------------------===//
// Architecture
//===----------------------------------------------------------------------===//

class SC_Attr<string name, string attrMnemonic, list<Trait> traits = []> : AttrDef<SC_Dialect, name, traits> {
  let mnemonic = attrMnemonic;
}

def SC_SingleAttr : SC_Attr<"Single", "single"> {
  let summary = "A native single-qubit gate";
  let description = [{
        A native single-qubit gate of a superconducting chip: a QCC gate kind, available on every active qubit, and
        its nominal duration in ticks of the architecture's `time_unit_ns`.

        Example:
        ```mlir
        #sc.single<sx, duration = 40>
        ```
    }];

  let parameters = (ins
    "::qcc::SingleGateKind":$kind,
    SC_DurationParameter<"nominal duration in ticks">:$duration
  );

  let assemblyFormat = "`<` $kind (`,` struct($duration)^)? `>`";
  let genVerifyDecl = 1;
}

def SC_PairAttr : SC_Attr<"Pair", "pair"> {
  let summary = "A native two-qubit gate and the directed qubit pairs it acts on";
  let description = [{
        A native two-qubit gate of a superconducting chip: a QCC gate kind, its nominal duration in ticks and the
        directed qubit pairs it acts on. `[a, b]` means the gate with `a` as its first operand. A gate that works both
        ways lists both directions.

        Example:
        ```mlir
        #sc.pair<cz, duration = 60, pairs = [[0, 1], [1, 0]]>
        ```
    }];

  let parameters = (ins
    "::qcc::PairGateKind":$kind,
    SC_DurationParameter<"nominal duration in ticks">:$duration,
    SC_QubitPairsParameter<"the directed pairs the gate acts on">:$pairs
  );

  let assemblyFormat = "`<` $kind `,` struct($duration, $pairs) `>`";
  let genVerifyDecl = 1;
}

def SC_ArchitectureAttr : SC_Attr<"Architecture", "architecture"> {
  let summary = "What a superconducting chip is";
  let description = [{
        The part of a superconducting device that changes only with new hardware:

        - `num_qubits`: the qubits are numbered 0 to `num_qubits` - 1, the hardware's qubit index.
        - `inactive`: qubits that cannot hold program qubits. They keep their index; pairs that touch them may be
          listed and are ignored.
        - `time_unit_ns`: the length of a tick in nanoseconds; every duration is an integer number of ticks. Required
          when the architecture or its calibration gives a duration.
        - `single`: the native single-qubit gates, each available on every active qubit.
        - `pair`: the native two-qubit gates, with the directed qubit pairs they act on. The couplers follow from
          these.
        - `measure_duration`, `reset_duration`: nominal durations of a measurement and of a reset, in ticks.

        Example:
        ```mlir
        #sc.architecture<num_qubits = 3, inactive = [2], time_unit_ns = 1.0,
          single = [#sc.single<sx, duration = 40>],
          pair = [#sc.pair<cz, duration = 60, pairs = [[0, 1], [1, 0], [1, 2], [2, 1]]>],
          measure_duration = 1500>
        ```
    }];

  let parameters = (ins
    "int64_t":$num_qubits,
    SC_ArrayParameter<"int64_t", "inactive qubits">:$inactive,
    SC_NumberParameter<"length of a tick in ns">:$time_unit_ns,
    SC_ArrayParameter<"::qcc::sc::SingleAttr", "native single-qubit gates">:$single,
    SC_ArrayParameter<"::qcc::sc::PairAttr", "native two-qubit gates">:$pair,
    SC_DurationParameter<"nominal duration of a measurement in ticks">:$measure_duration,
    SC_DurationParameter<"nominal duration of a reset in ticks">:$reset_duration
  );

  let assemblyFormat = "`<` struct(params) `>`";
  let genVerifyDecl = 1;
}

//===----------------------------------------------------------------------===//
// Calibration
//===----------------------------------------------------------------------===//

def SC_QubitCalAttr : SC_Attr<"QubitCal", "qubit_cal"> {
  let summary = "Calibration figures of one qubit";
  let description = [{
        What a calibration run measured on one qubit; every figure may be missing:

        - `t1_ns`: energy relaxation time.
        - `t2_star_ns`: dephasing time measured without echo (Ramsey).
        - `t2_echo_ns`: dephasing time with one refocusing pulse (Hahn echo).
        - `readout_fidelity`: probability that a measurement reports the right result, averaged over |0> and |1>.
        - `metrics`: any other figure a vendor publishes (a readout error, leakage, ...), by name.

        Example:
        ```mlir
        #sc.qubit_cal<0, t1_ns = 41200.0, t2_star_ns = 23100.0, readout_fidelity = 0.962,
                      metrics = {readout_p0_given_1 = 0.051}>
        ```
    }];

  let parameters = (ins
    "int64_t":$qubit,
    SC_NumberParameter<"T1 in ns">:$t1_ns,
    SC_NumberParameter<"T2* in ns">:$t2_star_ns,
    SC_NumberParameter<"T2 echo in ns">:$t2_echo_ns,
    SC_NumberParameter<"readout fidelity">:$readout_fidelity,
    SC_MetricsParameter:$metrics
  );

  let assemblyFormat = [{
    `<` $qubit (`,` struct($t1_ns, $t2_star_ns, $t2_echo_ns, $readout_fidelity, $metrics)^)? `>`
  }];
  let genVerifyDecl = 1;
}

def SC_SingleCalAttr : SC_Attr<"SingleCal", "single_cal"> {
  let summary = "Calibration figures of a single-qubit gate on one qubit";
  let description = [{
        What a calibration run measured for a single-qubit gate on one qubit; every figure may be missing:

        - `fidelity`: the average gate fidelity; 1 - fidelity is its error.
        - `duration`: the duration in ticks, where it differs from the nominal one.
        - `metrics`: any other figure a vendor publishes (a readout error, leakage, ...), by name.

        Example:
        ```mlir
        #sc.single_cal<sx, 0, fidelity = 0.9991>
        ```
    }];

  let parameters = (ins
    "::qcc::SingleGateKind":$kind,
    "int64_t":$qubit,
    SC_NumberParameter<"average gate fidelity">:$fidelity,
    SC_DurationParameter<"calibrated duration in ticks">:$duration,
    SC_MetricsParameter:$metrics
  );

  let assemblyFormat = "`<` $kind `,` $qubit (`,` struct($fidelity, $duration, $metrics)^)? `>`";
  let genVerifyDecl = 1;
}

def SC_PairCalAttr : SC_Attr<"PairCal", "pair_cal"> {
  let summary = "Calibration figures of a two-qubit gate on one directed qubit pair";
  let description = [{
        What a calibration run measured for a two-qubit gate on one directed pair; every figure may be missing. A
        vendor figure for an unordered pair is written to both directions.

        - `fidelity`: the average gate fidelity; 1 - fidelity is its error.
        - `duration`: the duration in ticks, where it differs from the nominal one.
        - `metrics`: any other figure a vendor publishes (a readout error, leakage, ...), by name.

        Example:
        ```mlir
        #sc.pair_cal<cz, [0, 1], fidelity = 0.9912, duration = 56, metrics = {leakage = 0.0021}>
        ```
    }];

  let parameters = (ins
    "::qcc::PairGateKind":$kind,
    SC_QubitPairParameter<"the directed pair">:$pair,
    SC_NumberParameter<"average gate fidelity">:$fidelity,
    SC_DurationParameter<"calibrated duration in ticks">:$duration,
    SC_MetricsParameter:$metrics
  );

  let assemblyFormat = "`<` $kind `,` $pair (`,` struct($fidelity, $duration, $metrics)^)? `>`";
  let genVerifyDecl = 1;
}

def SC_CalibrationAttr : SC_Attr<"Calibration", "calibration"> {
  let summary = "How well a superconducting chip performs, as of one calibration run";
  let description = [{
        The part of a superconducting device that changes with every calibration run. Entries are per qubit, per
        single-qubit gate and qubit, and per two-qubit gate and directed pair; any entry may be missing.

        - `id`: the calibration's identifier, which a compiled program keeps. Its form is up to the vendor (a UUID, a
          timestamp, a run number, ...).
        - `timestamp`: when the calibration was taken, as an ISO 8601 string.
        - `qubits`, `single`, `pair`: the entries.

        Example:
        ```mlir
        #sc.calibration<id = "run-17", timestamp = "2026-11-10T05:42:17Z",
          qubits = [#sc.qubit_cal<0, t1_ns = 41200.0>],
          pair = [#sc.pair_cal<cz, [0, 1], fidelity = 0.9912>]>
        ```
    }];

  let parameters = (ins
    StringRefParameter<"the calibration's identifier">:$id,
    StringRefParameter<"when the calibration was taken (ISO 8601)">:$timestamp,
    SC_ArrayParameter<"::qcc::sc::QubitCalAttr", "per-qubit figures">:$qubits,
    SC_ArrayParameter<"::qcc::sc::SingleCalAttr", "per single-qubit gate and qubit figures">:$single,
    SC_ArrayParameter<"::qcc::sc::PairCalAttr", "per two-qubit gate and directed pair figures">:$pair
  );

  let assemblyFormat = "`<` struct(params) `>`";
  let genVerifyDecl = 1;
}

//===----------------------------------------------------------------------===//
// Device
//===----------------------------------------------------------------------===//

def SC_DeviceAttr : SC_Attr<"Device", "device", [QCC_DeviceAttrInterface]> {
  let summary = "A superconducting device: its architecture and, optionally, its calibration";
  let description = [{
        The device description of a superconducting chip. It is a possible value of the module attribute
        `qcc.device`.

        - `name`: a human-readable name.
        - `architecture`: what the chip is (`#sc.architecture`).
        - `calibration`: how well it performs today (`#sc.calibration`), optional.

        The verifier checks that the calibration fits the architecture: its qubits exist, its gates and pairs are
        native, and the architecture gives a time unit if the calibration gives durations.

        Passes read it through the `SCDevice` C++ class rather than through the attribute directly.

        Example:
        ```mlir
        #sc.device<name = "toy", architecture = #arch, calibration = #cal>
        ```
    }];

  let parameters = (ins
    StringRefParameter<"human-readable device name">:$name,
    "::qcc::sc::ArchitectureAttr":$architecture,
    OptionalParameter<"::qcc::sc::CalibrationAttr", "the calibration, if any">:$calibration
  );

  let assemblyFormat = "`<` struct(params) `>`";
  let genVerifyDecl = 1;
}

#endif // INCLUDE_QCC_DIALECT_SC_IR_SCATTRS_TD_
