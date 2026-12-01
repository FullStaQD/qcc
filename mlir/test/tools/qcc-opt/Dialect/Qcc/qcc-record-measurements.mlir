// RUN: qcc-opt %s --qcc-record-measurements --split-input-file | FileCheck %s

// Every measurement of the entry point is recorded before the return, in program order.
// CHECK-LABEL: func.func @records
func.func @records() attributes {qcc.entry_point} {
  %q0 = qcc.static_ref [0] : !qcc.qubit_ref
  %q1 = qcc.static_ref [1] : !qcc.qubit_ref
  %m0 = qref.measure z %q0 : !qcc.qubit_ref -> i1
  qref.single h %q1 : !qcc.qubit_ref
  %m1 = qref.measure z %q1 : !qcc.qubit_ref -> i1
  %m2 = qref.measure x %q0 : !qcc.qubit_ref -> i1
  return
}
// CHECK:      %[[M0:.*]] = qref.measure z
// CHECK:      %[[M1:.*]] = qref.measure z
// CHECK-NEXT: %[[M2:.*]] = qref.measure x
// CHECK-NEXT: qcc.record_int %[[M0]] : i1
// CHECK-NEXT: qcc.record_int %[[M1]] : i1
// CHECK-NEXT: qcc.record_int %[[M2]] : i1
// CHECK-NEXT: return

// -----

// An entry point with results declares its outputs.
// CHECK-LABEL: func.func @has_results
func.func @has_results() -> i1 attributes {qcc.entry_point} {
  %q = qcc.static_ref [0] : !qcc.qubit_ref
  %m = qref.measure z %q : !qcc.qubit_ref -> i1
  return %m : i1
}
// CHECK-NOT: qcc.record_int

// -----

// An entry point which already records, declares its outputs.
// CHECK-LABEL: func.func @records_already
func.func @records_already() attributes {qcc.entry_point} {
  %q = qcc.static_ref [0] : !qcc.qubit_ref
  %m0 = qref.measure z %q : !qcc.qubit_ref -> i1
  %m1 = qref.measure z %q : !qcc.qubit_ref -> i1
  qcc.record_int %m1 : i1
  return
}
// CHECK:      qref.measure z
// CHECK-NEXT: %[[M1:.*]] = qref.measure z
// CHECK-NEXT: qcc.record_int %[[M1]] : i1
// CHECK-NEXT: return

// -----

// Functions other than the entry point are left alone.
// CHECK-LABEL: func.func @not_entry
func.func @not_entry() {
  %q = qcc.static_ref [0] : !qcc.qubit_ref
  %m = qref.measure z %q : !qcc.qubit_ref -> i1
  return
}
// CHECK-NOT: qcc.record_int
