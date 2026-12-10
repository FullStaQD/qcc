// RUN: qcc-opt %s --split-input-file --verify-diagnostics

//===----------------------------------------------------------------------===//
// Architecture
//===----------------------------------------------------------------------===//

// expected-error @+1 {{num_qubits must be positive, got 0}}
#arch = #sc.architecture<num_qubits = 0>

// -----

// expected-error @+1 {{qubit 3 in 'inactive' is out of range: the device has 3 qubits}}
#arch = #sc.architecture<num_qubits = 3, inactive = [3]>

// -----

// expected-error @+1 {{qubit 1 is listed twice in 'inactive'}}
#arch = #sc.architecture<num_qubits = 3, inactive = [1, 1]>

// -----

// expected-error @+1 {{single-qubit gate 'sx' is listed twice}}
#arch = #sc.architecture<num_qubits = 3, single = [#sc.single<sx>, #sc.single<rz>, #sc.single<sx>]>

// -----

// expected-error @+1 {{two-qubit gate 'cz' is listed twice}}
#arch = #sc.architecture<num_qubits = 3, pair = [#sc.pair<cz, pairs = [[0, 1]]>, #sc.pair<cz, pairs = [[1, 2]]>]>

// -----

// expected-error @+1 {{qubit 3 in a pair of 'cz' is out of range: the device has 3 qubits}}
#arch = #sc.architecture<num_qubits = 3, pair = [#sc.pair<cz, pairs = [[0, 1], [2, 3]]>]>

// -----

// expected-error @+1 {{qubit -1 in a pair of 'cz' is out of range: the device has 3 qubits}}
#arch = #sc.architecture<num_qubits = 3, pair = [#sc.pair<cz, pairs = [[-1, 0]]>]>

// -----

// expected-error @+1 {{pair [1, 1] of 'cz' names qubit 1 twice}}
#pair = #sc.pair<cz, pairs = [[0, 1], [1, 1]]>

// -----

// expected-error @+1 {{pair [0, 1] of 'cx' is listed twice}}
#pair = #sc.pair<cx, pairs = [[0, 1], [1, 0], [0, 1]]>

// -----

// expected-error @+1 {{duration of 'sx' must be a non-negative number of ticks, got -40}}
#single = #sc.single<sx, duration = -40>

// -----

// expected-error @+1 {{duration of 'cz' must be a non-negative number of ticks, got -60}}
#pair = #sc.pair<cz, duration = -60, pairs = [[0, 1]]>

// -----

// expected-error @+1 {{measure_duration must be a non-negative number of ticks, got -1500}}
#arch = #sc.architecture<num_qubits = 1, time_unit_ns = 1.0, measure_duration = -1500>

// -----

// expected-error @+1 {{reset_duration must be a non-negative number of ticks, got -1}}
#arch = #sc.architecture<num_qubits = 1, time_unit_ns = 1.0, reset_duration = -1>

// -----

// expected-error @+1 {{time_unit_ns must be a positive number of ns, got 0.0}}
#arch = #sc.architecture<num_qubits = 1, time_unit_ns = 0.0>

// -----

// expected-error @+1 {{durations are given in ticks, but time_unit_ns is missing}}
#arch = #sc.architecture<num_qubits = 1, single = [#sc.single<sx, duration = 40>]>

// -----

//===----------------------------------------------------------------------===//
// Calibration entries
//===----------------------------------------------------------------------===//

// expected-error @+1 {{t1_ns of qubit 0 must be a non-negative number of ns, got -1.0}}
#qubit = #sc.qubit_cal<0, t1_ns = -1.0>

// -----

// expected-error @+1 {{t2_star_ns of qubit 0 must be a non-negative number of ns, got -1.0}}
#qubit = #sc.qubit_cal<0, t2_star_ns = -1.0>

// -----

// expected-error @+1 {{t2_echo_ns of qubit 0 must be a non-negative number of ns, got -1.0}}
#qubit = #sc.qubit_cal<0, t2_echo_ns = -1.0>

// -----

// expected-error @+1 {{readout_fidelity of qubit 0 must lie in [0, 1], got 1.5}}
#qubit = #sc.qubit_cal<0, readout_fidelity = 1.5>

// -----

// expected-error @+1 {{fidelity of 'sx' on qubit 0 must lie in [0, 1], got -0.1}}
#single = #sc.single_cal<sx, 0, fidelity = -0.1>

// -----

// expected-error @+1 {{duration of 'sx' on qubit 0 must be a non-negative number of ticks, got -40}}
#single = #sc.single_cal<sx, 0, duration = -40>

// -----

// expected-error @+1 {{fidelity of 'cz' on [0, 1] must lie in [0, 1], got 1.01}}
#pair = #sc.pair_cal<cz, [0, 1], fidelity = 1.01>

// -----

// expected-error @+1 {{duration of 'cz' on [0, 1] must be a non-negative number of ticks, got -56}}
#pair = #sc.pair_cal<cz, [0, 1], duration = -56>

// -----

// expected-error @+2 {{metric 'leakage' is given twice}}
// expected-error @+1 {{failed to parse SC_PairCalAttr parameter 'metrics'}}
#pair = #sc.pair_cal<cz, [0, 1], metrics = {leakage = 0.1, leakage = 0.2}>

// -----

// expected-error @+2 {{expected a number, got true}}
// expected-error @+1 {{failed to parse SC_QubitCalAttr parameter 'readout_fidelity'}}
#qubit = #sc.qubit_cal<0, readout_fidelity = true>

// -----

//===----------------------------------------------------------------------===//
// Calibration
//===----------------------------------------------------------------------===//

// expected-error @+1 {{qubit 0 is calibrated twice}}
#cal = #sc.calibration<id = "c", timestamp = "t", qubits = [#sc.qubit_cal<0>, #sc.qubit_cal<0, t1_ns = 1.0>]>

// -----

// expected-error @+1 {{'sx' on qubit 0 is calibrated twice}}
#cal = #sc.calibration<id = "c", timestamp = "t", single = [#sc.single_cal<sx, 0>, #sc.single_cal<sx, 0>]>

// -----

// expected-error @+1 {{'cz' on [0, 1] is calibrated twice}}
#cal = #sc.calibration<id = "c", timestamp = "t", pair = [#sc.pair_cal<cz, [0, 1]>, #sc.pair_cal<cz, [0, 1]>]>

// -----

//===----------------------------------------------------------------------===//
// Device: the calibration must fit the architecture
//===----------------------------------------------------------------------===//

#arch = #sc.architecture<num_qubits = 3, single = [#sc.single<sx>], pair = [#sc.pair<cz, pairs = [[0, 1], [1, 2]]>]>
#cal = #sc.calibration<id = "c", timestamp = "t", qubits = [#sc.qubit_cal<3>]>
// expected-error @+1 {{qubit 3 of a qubit calibration is out of range: the device has 3 qubits}}
#device = #sc.device<name = "d", architecture = #arch, calibration = #cal>

// -----

#arch = #sc.architecture<num_qubits = 3, single = [#sc.single<sx>], pair = [#sc.pair<cz, pairs = [[0, 1], [1, 2]]>]>
#cal = #sc.calibration<id = "c", timestamp = "t", single = [#sc.single_cal<sx, 3>]>
// expected-error @+1 {{qubit 3 of a 'sx' calibration is out of range: the device has 3 qubits}}
#device = #sc.device<name = "d", architecture = #arch, calibration = #cal>

// -----

#arch = #sc.architecture<num_qubits = 3, single = [#sc.single<sx>], pair = [#sc.pair<cz, pairs = [[0, 1], [1, 2]]>]>
#cal = #sc.calibration<id = "c", timestamp = "t", pair = [#sc.pair_cal<cz, [2, 3]>]>
// expected-error @+1 {{qubit 3 of a 'cz' calibration is out of range: the device has 3 qubits}}
#device = #sc.device<name = "d", architecture = #arch, calibration = #cal>

// -----

#arch = #sc.architecture<num_qubits = 3, single = [#sc.single<sx>], pair = [#sc.pair<cz, pairs = [[0, 1], [1, 2]]>]>
#cal = #sc.calibration<id = "c", timestamp = "t", single = [#sc.single_cal<x, 0, fidelity = 0.999>]>
// expected-error @+1 {{calibration for single-qubit gate 'x', which the architecture does not have}}
#device = #sc.device<name = "d", architecture = #arch, calibration = #cal>

// -----

#arch = #sc.architecture<num_qubits = 3, single = [#sc.single<sx>], pair = [#sc.pair<cz, pairs = [[0, 1], [1, 2]]>]>
#cal = #sc.calibration<id = "c", timestamp = "t", pair = [#sc.pair_cal<cx, [0, 1], fidelity = 0.99>]>
// expected-error @+1 {{calibration for two-qubit gate 'cx', which the architecture does not have}}
#device = #sc.device<name = "d", architecture = #arch, calibration = #cal>

// -----

// `cz` is listed on [0, 1] only, so [1, 0] is a pair the architecture does not have.
#arch = #sc.architecture<num_qubits = 3, single = [#sc.single<sx>], pair = [#sc.pair<cz, pairs = [[0, 1], [1, 2]]>]>
#cal = #sc.calibration<id = "c", timestamp = "t", pair = [#sc.pair_cal<cz, [1, 0], fidelity = 0.99>]>
// expected-error @+1 {{calibration for 'cz' on [1, 0], a pair the architecture does not list for it}}
#device = #sc.device<name = "d", architecture = #arch, calibration = #cal>

// -----

#arch = #sc.architecture<num_qubits = 1>
// expected-error @+1 {{name must not be empty}}
#device = #sc.device<name = "", architecture = #arch>

// -----

#arch = #sc.architecture<num_qubits = 2, pair = [#sc.pair<cz, pairs = [[0, 1]]>]>
#cal = #sc.calibration<id = "c", timestamp = "t", pair = [#sc.pair_cal<cz, [0, 1], duration = 56>]>
// expected-error @+1 {{the calibration gives durations in ticks, but the architecture has no time_unit_ns}}
#device = #sc.device<name = "d", architecture = #arch, calibration = #cal>
