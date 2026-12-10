// A device with nine qubits on a 3x3 square lattice; qubit 8 is inactive. The calibration is deliberately incomplete,
// to show how missing data is handled. The numbers are illustrative.
//
//   0 ── 1 ── 2
//   │    │    │
//   3 ── 4 ── 5
//   │    │    │
//   6 ── 7 ── 8

#arch = #sc.architecture<
  num_qubits = 9,
  inactive = [8],
  // Durations are in ticks of 1 ns.
  time_unit_ns = 1.0,
  single = [#sc.single<sx, duration = 40>],
  // cz works in both directions, so every pair is listed both ways.
  pair = [#sc.pair<cz, duration = 60,
                   pairs = [[0, 1], [1, 0], [1, 2], [2, 1], [3, 4], [4, 3], [4, 5], [5, 4],
                            [6, 7], [7, 6], [7, 8], [8, 7], [0, 3], [3, 0], [1, 4], [4, 1],
                            [2, 5], [5, 2], [3, 6], [6, 3], [4, 7], [7, 4], [5, 8], [8, 5]]>],
  measure_duration = 1500>

// The identifier is opaque; its form is up to the vendor.
#cal = #sc.calibration<id = "8f2c0d6e-3b1a-4c55-9d7e-2a6f1e0b9c41", timestamp = "2026-11-10T05:42:17Z",
  qubits = [
    #sc.qubit_cal<0, t1_ns = 41200.0, t2_star_ns = 23100.0, t2_echo_ns = 38800.0, readout_fidelity = 0.962,
                  metrics = {readout_p0_given_1 = 0.051, readout_p1_given_0 = 0.025}>,
    #sc.qubit_cal<1, t1_ns = 35600.0, t2_star_ns = 17400.0, t2_echo_ns = 31000.0, readout_fidelity = 0.948>,
    // Qubit 2: no T2 at all.
    #sc.qubit_cal<2, t1_ns = 52300.0, readout_fidelity = 0.971>,
    // Qubit 3: T2 echo only.
    #sc.qubit_cal<3, t1_ns = 38000.0, t2_echo_ns = 35200.0, readout_fidelity = 0.955>,
    // Qubit 7: T2* only.
    #sc.qubit_cal<7, t1_ns = 33100.0, t2_star_ns = 19800.0, readout_fidelity = 0.941>
    // Qubits 4, 5, 6: no entry. Qubit 8: inactive.
  ],
  single = [
    #sc.single_cal<sx, 0, fidelity = 0.9991>,
    #sc.single_cal<sx, 1, fidelity = 0.9987>
    // sx on the other qubits: no entry.
  ],
  pair = [
    // A calibrated duration: 56 ticks instead of the nominal 60.
    #sc.pair_cal<cz, [0, 1], fidelity = 0.9912, duration = 56>,
    #sc.pair_cal<cz, [1, 0], fidelity = 0.9912, duration = 56>,
    #sc.pair_cal<cz, [1, 4], fidelity = 0.9930, metrics = {leakage = 0.0021}>,
    #sc.pair_cal<cz, [4, 1], fidelity = 0.9930, metrics = {leakage = 0.0021}>,
    // Only one direction calibrated: cz on [7, 6] has no entry.
    #sc.pair_cal<cz, [6, 7], fidelity = 0.9856>
    // Other pairs: no entry; passes count those gates.
  ]>

module attributes {qcc.device = #sc.device<name = "toy-grid-3x3", architecture = #arch, calibration = #cal>} {}
