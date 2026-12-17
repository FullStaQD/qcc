// RUN: qcc-opt %s --split-input-file --verify-diagnostics

//===----------------------------------------------------------------------===//
// The program
//===----------------------------------------------------------------------===//

// expected-error @below {{'builtin.module' op is an OpenQASM program ('oq3.version'), so it needs an entry function ('qcc.entry_point')}}
module attributes {oq3.version = #oq3.version<3, 1>} {}

// -----

// expected-error @below {{'func.func' op attribute 'oq3.version' is only valid on a module}}
func.func @f() attributes {oq3.version = #oq3.version<3, 1>} {
  return
}

// -----

// expected-error-re @below {{unsupported OpenQASM version 1.9, supported are {{.*}}}}
module attributes {oq3.version = #oq3.version<1, 9>} {}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-note @below {{the first entry function is here}}
  func.func @main() attributes {qcc.entry_point} {
    return
  }
  // expected-error @below {{'func.func' op is a second entry function, but a program has exactly one}}
  func.func @other() attributes {qcc.entry_point} {
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-error @below {{'llvm.func' op cannot be an entry point: oq3 allows only 'func.func' entry points}}
  llvm.func @main() attributes {qcc.entry_point} {
    llvm.return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-error @below {{'func.func' op is the entry function of an OpenQASM program, so it takes no arguments and returns no results}}
  func.func @main(%arg: i1) attributes {qcc.entry_point} {
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-error @below {{'func.func' op is a global definition, but the entry body has no 'oq3.defined @f' marker for its position}}
  func.func private @f()
  func.func @main() attributes {qcc.entry_point} {
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.defined' op marks '@g', which is no global definition of the module}}
    oq3.defined @g
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func private @f()
  func.func @main() attributes {qcc.entry_point} {
    // expected-note @below {{the first marker is here}}
    oq3.defined @f
    // expected-error @below {{'oq3.defined' op marks '@f' a second time}}
    oq3.defined @f
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func private @f()
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'func.call' op uses '@f' before its definition}}
    func.call @f() : () -> ()
    // expected-note @below {{it is defined here}}
    oq3.defined @f
    return
  }
}

// -----

// A definition may use itself and what is defined before it, but nothing defined after it.
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @f() {
    func.call @f() : () -> ()
    // expected-error @below {{'func.call' op uses '@g' before its definition}}
    func.call @g() : () -> ()
    return
  }
  func.func private @g()
  func.func @main() attributes {qcc.entry_point} {
    oq3.defined @f
    // expected-note @below {{it is defined here}}
    oq3.defined @g
    return
  }
}

// -----

func.func @not_entry() {
  // expected-error @below {{'oq3.defined' op is only valid directly in the entry function ('qcc.entry_point')}}
  oq3.defined @not_entry
  return
}

// -----

// expected-error @below {{'builtin.module' op attribute 'oq3.version' must be an '#oq3.version', got "3.1"}}
module attributes {oq3.version = "3.1"} {}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-error @below {{'func.func' op is the entry function of an OpenQASM program, so it needs a body of one block}}
  func.func private @main() attributes {qcc.entry_point}
}

// -----

//===----------------------------------------------------------------------===//
// Includes
//===----------------------------------------------------------------------===//

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-note @below {{the other include is here}}
    oq3.include "a.inc" id 0
    // expected-error @below {{'oq3.include' op has the id 0 of another include}}
    oq3.include "b.inc" id 0
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.qubit_decl' op is tagged 'oq3.from_include = 3', but no include has that id}}
    %q = oq3.qubit_decl "q" {oq3.from_include = 3} : !qcc.qubit_ref
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.include' op path must be non-empty, a single line, and not contain both kinds of quotes}}
    oq3.include "" id 0
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.qubit_decl' op attribute 'oq3.from_include' must be an include id, got "a.inc"}}
    %q = oq3.qubit_decl "q" {oq3.from_include = "a.inc"} : !qcc.qubit_ref
    return
  }
}

// -----

//===----------------------------------------------------------------------===//
// Directives
//===----------------------------------------------------------------------===//

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.pragma' op text must be a non-empty single line without leading whitespace}}
    oq3.pragma " x"
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.qubit_decl' op attribute 'oq3.annotations' must be an array of '#oq3.annotation', got ["x"]}}
    %q = oq3.qubit_decl "q" {oq3.annotations = ["x"]} : !qcc.qubit_ref
    return
  }
}

// -----

// expected-error @below {{annotation keyword must be a dotted identifier without '@', got '@ns'}}
func.func private @f() attributes {a = #oq3.annotation<"@ns", "">}

// -----

// expected-error @below {{'func.func' op has the unknown attribute 'oq3.unknown_attribute'}}
func.func private @f() attributes {oq3.unknown_attribute}

// -----

// expected-error @below {{'func.func' op attribute 'oq3.annotations' is only valid on a statement}}
func.func private @f() attributes {oq3.annotations = [#oq3.annotation<"ns.name", "">]}

// -----

// expected-error @below {{annotation content must be a single line}}
func.func private @f() attributes {a = #oq3.annotation<"ns.name", "a\nb">}

// -----

//===----------------------------------------------------------------------===//
// Declarations
//===----------------------------------------------------------------------===//

func.func @not_entry() {
  // expected-error @below {{'oq3.qubit_decl' op is only valid directly in the entry function ('qcc.entry_point')}}
  %q = oq3.qubit_decl "q" : !qcc.qubit_ref
  return
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %three = oq3.constant #oq3.int<3> : !oq3.int
    // expected-error @below {{'oq3.qubit_decl' op designator evaluates to 3, but the type has size 2}}
    %q = oq3.qubit_decl "q" [%three : !oq3.int] : !oq3.qreg<2>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %two = oq3.constant #oq3.int<2> : !oq3.int
    // expected-error @below {{'oq3.qubit_decl' op declares a single qubit, so it takes no designator}}
    %q = oq3.qubit_decl "q" [%two : !oq3.int] : !qcc.qubit_ref
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %c = oq3.declare "c" : !qcc.ref<!oq3.bit>
    %bit = qcc.ref.load %c : !qcc.ref<!oq3.bit>
    // expected-error @below {{'oq3.qubit_decl' op operand #0 must be integer, but got '!oq3.bit'}}
    %q = oq3.qubit_decl "q" [%bit : !oq3.bit] : !oq3.qreg<1>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.declare' op declares a variable of type 'tensor<2xi1>', which is not a classical scalar type of OpenQASM}}
    %i = oq3.declare "i" : !qcc.ref<tensor<2xi1>>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %bits = oq3.constant #oq3.bitstring<"01"> : !oq3.bits<2>
    // expected-error @below {{'oq3.declare' op initial value of type '!oq3.bits<2>' does not match the variable type '!oq3.bit'}}
    %c = oq3.declare "c" = %bits : !oq3.bits<2> : !qcc.ref<!oq3.bit>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %c = oq3.declare "c" : !qcc.ref<!oq3.bit>
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    // expected-error @below {{'oq3.subref' op cannot index a value of type '!oq3.bit', only a bit register, a sized integer, and a sized angle}}
    %c0 = oq3.subref %c[%zero] : !qcc.ref<!oq3.bit>, !oq3.int -> !qcc.ref<!oq3.bit>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %two = oq3.constant #oq3.int<2> : !oq3.int
    %q = oq3.qubit_decl "q" [%two : !oq3.int] : !oq3.qreg<2>
    // expected-error @below {{'oq3.qubit_index' op index 2 is out of range for size 2}}
    %q2 = oq3.qubit_index %q[%two] : !oq3.qreg<2>, !oq3.int
    return
  }
}

// -----

// The constant evaluator takes the width of `!oq3.int` from the data layout: 100 + 100 wraps to -56 in 8 bits.
module attributes {oq3.version = #oq3.version<3, 1>, dlti.dl_spec = #dlti.dl_spec<!oq3.int = 8>} {
  func.func @main() attributes {qcc.entry_point} {
    %hundred = oq3.constant #oq3.int<100> : !oq3.int
    %size = oq3.binary add %hundred, %hundred : !oq3.int
    // expected-error @below {{'oq3.qubit_decl' op designator evaluates to -56, but the type has size 200}}
    %q = oq3.qubit_decl "q" [%size : !oq3.int] : !oq3.qreg<200>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %one = oq3.constant #oq3.int<1> : !oq3.int
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    %size = oq3.binary div %one, %zero : !oq3.int
    // expected-error @below {{'oq3.qubit_decl' op cannot evaluate the designator: division by zero in a constant expression}}
    %q = oq3.qubit_decl "q" [%size : !oq3.int] : !oq3.qreg<1>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %n = oq3.declare "n" : !qcc.ref<!oq3.int>
    %size = qcc.ref.load %n : !qcc.ref<!oq3.int>
    // expected-error @below {{'oq3.qubit_decl' op designator must be a constant expression}}
    %q = oq3.qubit_decl "q" [%size : !oq3.int] : !oq3.qreg<1>
    return
  }
}

// -----

// A subexpression shared by several operators is evaluated once: this takes 2^60 steps otherwise.
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x0 = oq3.constant #oq3.int<1> : !oq3.int
    %x1 = oq3.binary mul %x0, %x0 : !oq3.int
    %x2 = oq3.binary mul %x1, %x1 : !oq3.int
    %x3 = oq3.binary mul %x2, %x2 : !oq3.int
    %x4 = oq3.binary mul %x3, %x3 : !oq3.int
    %x5 = oq3.binary mul %x4, %x4 : !oq3.int
    %x6 = oq3.binary mul %x5, %x5 : !oq3.int
    %x7 = oq3.binary mul %x6, %x6 : !oq3.int
    %x8 = oq3.binary mul %x7, %x7 : !oq3.int
    %x9 = oq3.binary mul %x8, %x8 : !oq3.int
    %x10 = oq3.binary mul %x9, %x9 : !oq3.int
    %x11 = oq3.binary mul %x10, %x10 : !oq3.int
    %x12 = oq3.binary mul %x11, %x11 : !oq3.int
    %x13 = oq3.binary mul %x12, %x12 : !oq3.int
    %x14 = oq3.binary mul %x13, %x13 : !oq3.int
    %x15 = oq3.binary mul %x14, %x14 : !oq3.int
    %x16 = oq3.binary mul %x15, %x15 : !oq3.int
    %x17 = oq3.binary mul %x16, %x16 : !oq3.int
    %x18 = oq3.binary mul %x17, %x17 : !oq3.int
    %x19 = oq3.binary mul %x18, %x18 : !oq3.int
    %x20 = oq3.binary mul %x19, %x19 : !oq3.int
    %x21 = oq3.binary mul %x20, %x20 : !oq3.int
    %x22 = oq3.binary mul %x21, %x21 : !oq3.int
    %x23 = oq3.binary mul %x22, %x22 : !oq3.int
    %x24 = oq3.binary mul %x23, %x23 : !oq3.int
    %x25 = oq3.binary mul %x24, %x24 : !oq3.int
    %x26 = oq3.binary mul %x25, %x25 : !oq3.int
    %x27 = oq3.binary mul %x26, %x26 : !oq3.int
    %x28 = oq3.binary mul %x27, %x27 : !oq3.int
    %x29 = oq3.binary mul %x28, %x28 : !oq3.int
    %x30 = oq3.binary mul %x29, %x29 : !oq3.int
    %x31 = oq3.binary mul %x30, %x30 : !oq3.int
    %x32 = oq3.binary mul %x31, %x31 : !oq3.int
    %x33 = oq3.binary mul %x32, %x32 : !oq3.int
    %x34 = oq3.binary mul %x33, %x33 : !oq3.int
    %x35 = oq3.binary mul %x34, %x34 : !oq3.int
    %x36 = oq3.binary mul %x35, %x35 : !oq3.int
    %x37 = oq3.binary mul %x36, %x36 : !oq3.int
    %x38 = oq3.binary mul %x37, %x37 : !oq3.int
    %x39 = oq3.binary mul %x38, %x38 : !oq3.int
    %x40 = oq3.binary mul %x39, %x39 : !oq3.int
    %x41 = oq3.binary mul %x40, %x40 : !oq3.int
    %x42 = oq3.binary mul %x41, %x41 : !oq3.int
    %x43 = oq3.binary mul %x42, %x42 : !oq3.int
    %x44 = oq3.binary mul %x43, %x43 : !oq3.int
    %x45 = oq3.binary mul %x44, %x44 : !oq3.int
    %x46 = oq3.binary mul %x45, %x45 : !oq3.int
    %x47 = oq3.binary mul %x46, %x46 : !oq3.int
    %x48 = oq3.binary mul %x47, %x47 : !oq3.int
    %x49 = oq3.binary mul %x48, %x48 : !oq3.int
    %x50 = oq3.binary mul %x49, %x49 : !oq3.int
    %x51 = oq3.binary mul %x50, %x50 : !oq3.int
    %x52 = oq3.binary mul %x51, %x51 : !oq3.int
    %x53 = oq3.binary mul %x52, %x52 : !oq3.int
    %x54 = oq3.binary mul %x53, %x53 : !oq3.int
    %x55 = oq3.binary mul %x54, %x54 : !oq3.int
    %x56 = oq3.binary mul %x55, %x55 : !oq3.int
    %x57 = oq3.binary mul %x56, %x56 : !oq3.int
    %x58 = oq3.binary mul %x57, %x57 : !oq3.int
    %x59 = oq3.binary mul %x58, %x58 : !oq3.int
    %x60 = oq3.binary mul %x59, %x59 : !oq3.int
    // expected-error @below {{'oq3.qubit_decl' op designator evaluates to 1, but the type has size 2}}
    %q = oq3.qubit_decl "q" [%x60 : !oq3.int] : !oq3.qreg<2>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %one = oq3.constant #oq3.int<1> : !oq3.int
    // expected-error @below {{'oq3.declare' op declares a variable of type '!oq3.bit', so it takes no designator}}
    %c = oq3.declare "c" [%one : !oq3.int] : !qcc.ref<!oq3.bit>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %two = oq3.constant #oq3.int<2> : !oq3.int
    %c = oq3.declare "c" [%two : !oq3.int] : !qcc.ref<!oq3.bits<2>>
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    // expected-error @below {{'oq3.subref' op the selection has type '!qcc.ref<!oq3.bit>', got '!qcc.ref<!oq3.bits<1>>'}}
    %c0 = oq3.subref %c[%zero] : !qcc.ref<!oq3.bits<2>>, !oq3.int -> !qcc.ref<!oq3.bits<1>>
    return
  }
}

// -----

//===----------------------------------------------------------------------===//
// Expressions
//===----------------------------------------------------------------------===//

// expected-error @below {{an integer literal has type '!oq3.int', got '!oq3.float'}}
%x = oq3.constant #oq3.int<1> : !oq3.float

// -----

// expected-error @below {{a bitstring of 2 bit(s) has type '!oq3.bits<2>', got '!oq3.bits<3>'}}
%x = oq3.constant #oq3.bitstring<"01"> : !oq3.bits<3>

// -----

// expected-error @below {{an integer literal is non-negative}}
%x = oq3.constant #oq3.int<-1> : !oq3.int

// -----

%a = oq3.constant #oq3.int<1> : !oq3.int
%b = oq3.constant #oq3.float<"1.0"> : !oq3.float
// expected-error @below {{'oq3.binary' op cannot apply 'add' to '!oq3.int' and '!oq3.float'}}
%c = oq3.binary add %a, %b : (!oq3.int, !oq3.float) -> !oq3.float

// -----

%f = oq3.constant #oq3.float<"1.0"> : !oq3.float
%a = oq3.cast %f implicit : !oq3.float -> !qcc.angle
// expected-error @below {{'oq3.binary' op cannot apply 'mul' to '!qcc.angle' and '!qcc.angle'}}
%c = oq3.binary mul %a, %a : !qcc.angle

// -----

%f = oq3.constant #oq3.float<"1.0"> : !oq3.float
// expected-error @below {{'oq3.cast' op unsupported cast from '!oq3.float' to '!oq3.bit'}}
%i = oq3.cast %f implicit : !oq3.float -> !oq3.bit

// -----

%c = oq3.declare "c" : !qcc.ref<!oq3.bit>
%b = qcc.ref.load %c : !qcc.ref<!oq3.bit>
// expected-error @below {{'oq3.unary' op cannot apply 'neg' to '!oq3.bit'}}
%n = oq3.unary neg %b : !oq3.bit

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %two = oq3.constant #oq3.int<2> : !oq3.int
    %q = oq3.qubit_decl "q" [%two : !oq3.int] : !oq3.qreg<2>
    // expected-error @below {{'oq3.measure' op measuring '!oq3.qreg<2>' cannot yield '!oq3.bits<3>' (a qubit yields a bit, n qubits yield n bits)}}
    %m = oq3.measure %q : !oq3.qreg<2> -> !oq3.bits<3>
    return
  }
}

// -----

// expected-error @below {{expected the text of a floating-point literal, got 'one'}}
%x = oq3.constant #oq3.float<"one"> : !oq3.float

// -----

// expected-error @below {{expected the text of a floating-point literal, got '1.2.3'}}
%x = oq3.constant #oq3.float<"1.2.3"> : !oq3.float

// -----

// expected-error @below {{expected the text of a floating-point literal, got 'e5'}}
%x = oq3.constant #oq3.float<"e5"> : !oq3.float

// -----

// expected-error @below {{expected the text of a floating-point literal, got '1-2'}}
%x = oq3.constant #oq3.float<"1-2"> : !oq3.float

// -----

// expected-error @below {{a floating-point literal has type '!oq3.float', got '!oq3.int'}}
%x = oq3.constant #oq3.float<"1.0"> : !oq3.int

// -----

// expected-error @below {{a bitstring is a non-empty string of '0' and '1', got '012'}}
%x = oq3.constant #oq3.bitstring<"012"> : !oq3.bits<3>

// -----

// expected-error @below {{'oq3.constant' op an integer constant has type 'i1' (bool), 'siN' or 'uiN', got 'i64'}}
%x = "oq3.constant"() {value = 1 : i64} : () -> i64

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %two = oq3.constant #oq3.int<2> : !oq3.int
    %q = oq3.qubit_decl "q" [%two : !oq3.int] : !oq3.qreg<2>
    %zero = oq3.constant #oq3.float<"0.0"> : !oq3.float
    // expected-error @below {{'oq3.qubit_index' op operand #1 must be integer, but got '!oq3.float'}}
    %q0 = oq3.qubit_index %q[%zero] : !oq3.qreg<2>, !oq3.float
    return
  }
}

// -----

//===----------------------------------------------------------------------===//
// Gate calls
//===----------------------------------------------------------------------===//

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %q = oq3.qubit_decl "q" : !qcc.qubit_ref
    // expected-error @below {{'oq3.gate_call' op calls the unknown gate 'h'}}
    // expected-note @below {{'h' is a standard gate; it needs an earlier 'include "stdgates.inc";'}}
    oq3.gate_call @h [%q : !qcc.qubit_ref]
    oq3.include "stdgates.inc" id 0
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    oq3.include "stdgates.inc" id 0
    %q = oq3.qubit_decl "q" : !qcc.qubit_ref
    // expected-error @below {{'oq3.gate_call' op gate 'cx' takes 0 parameter(s) and 2 qubit(s), got 0 and 1}}
    oq3.gate_call @cx [%q : !qcc.qubit_ref]
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %q = oq3.qubit_decl "q" : !qcc.qubit_ref
    // expected-error @below {{'oq3.gate_call' op gate 'gphase' takes 1 parameter(s) and 0 qubit(s), got 0 and 1}}
    oq3.gate_call @gphase [%q : !qcc.qubit_ref]
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    oq3.include "stdgates.inc" id 0
    %two = oq3.constant #oq3.int<2> : !oq3.int
    %three = oq3.constant #oq3.int<3> : !oq3.int
    %a = oq3.qubit_decl "a" [%two : !oq3.int] : !oq3.qreg<2>
    %b = oq3.qubit_decl "b" [%three : !oq3.int] : !oq3.qreg<3>
    // expected-error @below {{'oq3.gate_call' op registers of sizes 2 and 3 cannot be broadcast together}}
    oq3.gate_call @cx [%a, %b : !oq3.qreg<2>, !oq3.qreg<3>]
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-note @below {{'@f' is defined here}}
  func.func private @f()
  func.func @main() attributes {qcc.entry_point} {
    oq3.defined @f
    // expected-error @below {{'oq3.gate_call' op calls '@f', which is not a gate}}
    oq3.gate_call @f
    return
  }
}

// -----

// expected-error @below {{size must be non-negative, got -1}}
func.func private @f() -> !oq3.qreg<-1>

//===----------------------------------------------------------------------===//
// Data layout of the native types
//===----------------------------------------------------------------------===//

// -----

// expected-error @below {{the data layout entry for '!oq3.int' must be a positive integer}}
module attributes {dlti.dl_spec = #dlti.dl_spec<!oq3.int = 0>} {}

// -----

// expected-error @below {{the data layout entry for '!oq3.int' must be a positive integer}}
module attributes {dlti.dl_spec = #dlti.dl_spec<!oq3.int = "wide">} {}

// -----

// expected-error @below {{the data layout entry for '!oq3.float' must be 16, 32, 64 or 128}}
module attributes {dlti.dl_spec = #dlti.dl_spec<!oq3.float = 48>} {}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.declare' op cannot be both an input and an output}}
    %x = oq3.declare input output "x" : !qcc.ref<!oq3.int>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %one = oq3.constant #oq3.int<1> : !oq3.int
    // expected-error @below {{'oq3.declare' op an input or output has no initial value}}
    %x = oq3.declare input "x" = %one : !oq3.int : !qcc.ref<!oq3.int>
    return
  }
}

// -----

// expected-error @below {{'oq3.declare' op an input or output is only valid directly in the entry function}}
%x = oq3.declare output "x" : !qcc.ref<!oq3.int>

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %eight = oq3.constant #oq3.int<8> : !oq3.int
    // expected-error @below {{'oq3.declare' op designator evaluates to 8, but the type has size 32}}
    %x = oq3.declare "x" [%eight : !oq3.int] : !qcc.ref<si32>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %one = oq3.constant #oq3.int<1> : !oq3.int
    // expected-error @below {{'oq3.declare' op declares a variable of type '!oq3.int', so it takes no designator}}
    %x = oq3.declare "x" [%one : !oq3.int] : !qcc.ref<!oq3.int>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-error @below {{'oq3.const' op has the type 'tensor<2xi1>', which is not a classical scalar type of OpenQASM}}
  oq3.const @c : tensor<2xi1> {
    %lit = oq3.constant #oq3.int<1> : !oq3.int
    oq3.yield %lit : !oq3.int
  }
  func.func @main() attributes {qcc.entry_point} {
    oq3.defined @c
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-error @below {{'oq3.const' op yields a value of type '!oq3.int', but has the type 'si32'}}
  oq3.const @c : si32 {
    %lit = oq3.constant #oq3.int<1> : !oq3.int
    oq3.yield %lit : !oq3.int
  }
  func.func @main() attributes {qcc.entry_point} {
    oq3.defined @c
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  oq3.const @c : !oq3.int {
    // expected-error @below {{'oq3.declare' op is not allowed in the initializer of a constant}}
    %x = oq3.declare "x" : !qcc.ref<!oq3.int>
    %lit = oq3.constant #oq3.int<1> : !oq3.int
    oq3.yield %lit : !oq3.int
  }
  func.func @main() attributes {qcc.entry_point} {
    oq3.defined @c
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.get_const' op refers to '@missing', which is not a global constant}}
    %c = oq3.get_const @missing : !oq3.int
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  oq3.const @c : si32 {
    %lit = oq3.constant #oq3.int<1> : !oq3.int
    %v = oq3.cast %lit implicit : !oq3.int -> si32
    oq3.yield %v : si32
  }
  func.func @main() attributes {qcc.entry_point} {
    oq3.defined @c
    // expected-error @below {{'oq3.get_const' op has the type '!oq3.int', but '@c' has the type 'si32'}}
    %c = oq3.get_const @c : !oq3.int
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  oq3.const @c : !oq3.int {
    %lit = oq3.constant #oq3.int<1> : !oq3.int
    oq3.yield %lit : !oq3.int
  }
  func.func @main() attributes {qcc.entry_point} {
    // expected-error @below {{'oq3.get_const' op uses '@c' before its definition}}
    %c = oq3.get_const @c : !oq3.int
    // expected-note @below {{it is defined here}}
    oq3.defined @c
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  oq3.const @c : !oq3.int {
    // expected-error @below {{'oq3.get_const' op uses '@c' in its own initializer}}
    %c = oq3.get_const @c : !oq3.int
    oq3.yield %c : !oq3.int
  }
  func.func @main() attributes {qcc.entry_point} {
    oq3.defined @c
    return
  }
}

// -----

func.func @f() {
  // expected-error @below {{'oq3.const' op expects parent op 'builtin.module'}}
  oq3.const @c : !oq3.int {
    %lit = oq3.constant #oq3.int<1> : !oq3.int
    oq3.yield %lit : !oq3.int
  }
  return
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  // expected-error @below {{'oq3.const' op is a global definition, but the entry body has no 'oq3.defined @c' marker for its position}}
  oq3.const @c : !oq3.int {
    %lit = oq3.constant #oq3.int<1> : !oq3.int
    oq3.yield %lit : !oq3.int
  }
  func.func @main() attributes {qcc.entry_point} {
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<si32>
    %v = qcc.ref.load %x : !qcc.ref<si32>
    // expected-error @below {{'oq3.compound_assign' op 'land' is not a compound assignment operator}}
    oq3.compound_assign land %x, %v : !qcc.ref<si32>, si32
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<si32>
    %f = oq3.constant #oq3.float<"1.0"> : !oq3.float
    // expected-error @below {{'oq3.compound_assign' op cannot apply 'add' to a variable of type 'si32' and a value of type '!oq3.float' and store the result}}
    oq3.compound_assign add %x, %f : !qcc.ref<si32>, !oq3.float
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.int>
    %v = qcc.ref.load %x : !qcc.ref<!oq3.int>
    %i = oq3.constant #oq3.int<0> : !oq3.int
    // expected-error @below {{'oq3.index' op cannot index the bits of '!oq3.int', which has no specified width}}
    %b = oq3.index %v[%i] : !oq3.int, !oq3.int -> !oq3.bit
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %f = oq3.constant #oq3.float<"1.0"> : !oq3.float
    %i = oq3.constant #oq3.int<0> : !oq3.int
    // expected-error @below {{'oq3.index' op cannot index a value of type '!oq3.float', only a bit register, a sized integer, and a sized angle}}
    %b = oq3.index %f[%i] : !oq3.float, !oq3.int -> !oq3.bit
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<ui8>
    %v = qcc.ref.load %x : !qcc.ref<ui8>
    %i = oq3.constant #oq3.int<8> : !oq3.int
    // expected-error @below {{'oq3.index' op index 8 is out of range for size 8}}
    %b = oq3.index %v[%i] : ui8, !oq3.int -> !oq3.bit
    return
  }
}

// -----

// The diagnostic names the first position of a range that is out of range: 0, 3, 6, 9.
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.bits<8>>
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    %three = oq3.constant #oq3.int<3> : !oq3.int
    %ten = oq3.constant #oq3.int<10> : !oq3.int
    %r = oq3.range start %zero : !oq3.int step %three : !oq3.int stop %ten : !oq3.int
    // expected-error @below {{'oq3.subref' op cannot evaluate the slice: index 9 is out of range for size 8}}
    %s = oq3.subref %x[%r] : !qcc.ref<!oq3.bits<8>>, !oq3.range -> !qcc.ref<!oq3.bits<4>>
    return
  }
}

// -----

// Downwards: 7, 4, 1, -2 (the stop -10 counts from the end, so it is -2).
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.bits<8>>
    %seven = oq3.constant #oq3.int<7> : !oq3.int
    %three = oq3.constant #oq3.int<3> : !oq3.int
    %ten = oq3.constant #oq3.int<10> : !oq3.int
    %down = oq3.unary neg %three : !oq3.int
    %stop = oq3.unary neg %ten : !oq3.int
    %r = oq3.range start %seven : !oq3.int step %down : !oq3.int stop %stop : !oq3.int
    // expected-error @below {{'oq3.subref' op cannot evaluate the slice: index -2 is out of range for size 8}}
    %s = oq3.subref %x[%r] : !qcc.ref<!oq3.bits<8>>, !oq3.range -> !qcc.ref<!oq3.bits<4>>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.bits<8>>
    %v = qcc.ref.load %x : !qcc.ref<!oq3.bits<8>>
    %a = oq3.constant #oq3.int<1> : !oq3.int
    %b = oq3.constant #oq3.int<2> : !oq3.int
    %range = oq3.range start %a : !oq3.int stop %b : !oq3.int
    // expected-error @below {{'oq3.index' op the selection has type '!oq3.bits<2>', got '!oq3.bits<3>'}}
    %s = oq3.index %v[%range] : !oq3.bits<8>, !oq3.range -> !oq3.bits<3>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.bits<8>>
    %v = qcc.ref.load %x : !qcc.ref<!oq3.bits<8>>
    %a = oq3.constant #oq3.int<1> : !oq3.int
    %n = oq3.declare "n" : !qcc.ref<!oq3.int>
    %nv = qcc.ref.load %n : !qcc.ref<!oq3.int>
    %range = oq3.range start %a : !oq3.int stop %nv : !oq3.int
    // expected-error @below {{'oq3.index' op the range or set of a slice must be a constant expression}}
    %s = oq3.index %v[%range] : !oq3.bits<8>, !oq3.range -> !oq3.bits<2>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.bits<8>>
    %v = qcc.ref.load %x : !qcc.ref<!oq3.bits<8>>
    %i = oq3.constant #oq3.int<1> : !oq3.int
    // expected-error @below {{'oq3.index' op the selection has type '!oq3.bit', got '!oq3.bits<1>'}}
    %s = oq3.index %v[%i] : !oq3.bits<8>, !oq3.int -> !oq3.bits<1>
    return
  }
}

// -----

%f = oq3.constant #oq3.float<"1.0"> : !oq3.float
// expected-error @below {{'oq3.range' op operand #0 must be integer, but got '!oq3.float'}}
%r = oq3.range start %f : !oq3.float

// -----

// expected-error @below {{'oq3.set' op a set has at least one element}}
%s = "oq3.set"() : () -> !oq3.set

// -----

%i = oq3.constant #oq3.int<1> : !oq3.int
// expected-error @below {{'oq3.discard' op is only valid directly in the entry function ('qcc.entry_point')}}
oq3.discard %i : !oq3.int

// -----

%i = oq3.constant #oq3.int<1> : !oq3.int
// expected-error @below {{'oq3.builtin_call' op 'sin' cannot be applied to ('!oq3.int')}}
%s = oq3.builtin_call sin(%i : !oq3.int) : !oq3.float

// -----

%f = oq3.constant #oq3.float<"1.0"> : !oq3.float
// expected-error @below {{'oq3.builtin_call' op 'sin' has the result type '!oq3.float', got '!oq3.int'}}
%s = oq3.builtin_call sin(%f : !oq3.float) : !oq3.int

// -----

%i = oq3.constant #oq3.int<1> : !oq3.int
// expected-error @below {{'oq3.binary' op 'lt' of '!oq3.int' and '!oq3.int' has type 'i1', got '!oq3.int'}}
%r = oq3.binary lt %i, %i : !oq3.int

// -----

%i = oq3.constant #oq3.int<1> : !oq3.int
// expected-error @below {{'oq3.unary' op cannot apply 'lognot' to '!oq3.int'}}
%r = oq3.unary lognot %i : !oq3.int

// -----

// An angle is scaled by an unsigned integer of its size (or an unsized integer), not by a signed one.
func.func @f(%a: !qcc.angle<8>, %s: si8) {
  // expected-error @below {{'oq3.binary' op cannot apply 'mul' to '!qcc.angle<8>' and 'si8'}}
  %r = oq3.binary mul %a, %s : (!qcc.angle<8>, si8) -> !qcc.angle<8>
  return
}

// -----

// The bitwise operators need the bits of a sized angle.
func.func @f(%a: !qcc.angle) {
  // expected-error @below {{'oq3.unary' op cannot apply 'bitnot' to '!qcc.angle'}}
  %r = oq3.unary bitnot %a : !qcc.angle
  return
}

// -----

func.func @f(%a: !qcc.angle) {
  // expected-error @below {{'oq3.binary' op cannot apply 'and' to '!qcc.angle' and '!qcc.angle'}}
  %r = oq3.binary and %a, %a : !qcc.angle
  return
}

// -----

func.func @f(%a: !qcc.angle, %n: !oq3.int) {
  // expected-error @below {{'oq3.binary' op cannot apply 'shl' to '!qcc.angle' and '!oq3.int'}}
  %r = oq3.binary shl %a, %n : (!qcc.angle, !oq3.int) -> !qcc.angle
  return
}

// -----

%five = oq3.constant #oq3.int<5> : !oq3.int
// expected-error @below {{'oq3.cast' op only the integers 0 and 1 convert implicitly to '!oq3.bit', got 5}}
%r = oq3.cast %five implicit : !oq3.int -> !oq3.bit

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.bits<4>>
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    %four = oq3.constant #oq3.int<4> : !oq3.int
    %last = oq3.unary neg %four : !oq3.int
    %set = oq3.set %zero, %last : !oq3.int, !oq3.int
    // expected-error @below {{'oq3.subref' op selects bit 0 twice}}
    %r = oq3.subref %x[%set] : !qcc.ref<!oq3.bits<4>>, !oq3.set -> !qcc.ref<!oq3.bits<2>>
    return
  }
}

// -----

%i = oq3.constant #oq3.int<1> : !oq3.int
// expected-error @below {{'oq3.cast' op unsupported cast from '!oq3.int' to '!qcc.angle'}}
%r = oq3.cast %i : !oq3.int -> !qcc.angle

// -----

// expected-error @below {{'oq3.constant' op a floating-point constant has type 'f16', 'f32', 'f64' or 'f128', got 'f80'}}
%r = oq3.constant 1.0 : f80

// -----

// expected-error @below {{'oq3.constant' op an integer constant has type 'i1' (bool), 'siN' or 'uiN', got 'i8'}}
%r = oq3.constant 1 : i8

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %one = oq3.constant #oq3.int<1> : !oq3.int
    // expected-error @below {{'oq3.declare' op an input or output has no initial value}}
    %x = oq3.declare output "x" = %one : !oq3.int : !qcc.ref<!oq3.int>
    return
  }
}

// -----

// A range that runs against its step selects nothing.
module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.bits<8>>
    %v = qcc.ref.load %x : !qcc.ref<!oq3.bits<8>>
    %three = oq3.constant #oq3.int<3> : !oq3.int
    %one = oq3.constant #oq3.int<1> : !oq3.int
    %range = oq3.range start %three : !oq3.int stop %one : !oq3.int
    // expected-error @below {{'oq3.index' op cannot evaluate the slice: the range selects no element}}
    %s = oq3.index %v[%range] : !oq3.bits<8>, !oq3.range -> !oq3.bits<1>
    return
  }
}

// -----

module attributes {oq3.version = #oq3.version<3, 1>} {
  func.func @main() attributes {qcc.entry_point} {
    %x = oq3.declare "x" : !qcc.ref<!oq3.bits<8>>
    %zero = oq3.constant #oq3.int<0> : !oq3.int
    %range = oq3.range step %zero : !oq3.int
    // expected-error @below {{'oq3.subref' op cannot evaluate the slice: the step of a range must not be zero}}
    %s = oq3.subref %x[%range] : !qcc.ref<!oq3.bits<8>>, !oq3.range -> !qcc.ref<!oq3.bits<8>>
    return
  }
}

// -----

// A float does not narrow to an integer implicitly, only with an explicit cast.
%f = oq3.constant #oq3.float<"1.0"> : !oq3.float
// expected-error @below {{'oq3.cast' op the cast from '!oq3.float' to 'si32' is not implicit}}
%i = oq3.cast %f implicit : !oq3.float -> si32

// -----

%f = oq3.constant 1.0 : f64
// expected-error @below {{'oq3.cast' op the cast from 'f64' to 'f32' is not implicit}}
%g = oq3.cast %f implicit : f64 -> f32

// -----

// The implicit promotion of an integer to an angle takes two casts, through a float.
%i = oq3.constant #oq3.int<1> : !oq3.int
// expected-error @below {{'oq3.cast' op unsupported cast from '!oq3.int' to '!qcc.angle'}}
%a = oq3.cast %i implicit : !oq3.int -> !qcc.angle

// -----

module attributes {oq3.version = #oq3.version<3, 2>} {
  func.func @main() attributes {qcc.entry_point} {
    %f = oq3.constant #oq3.float<"2.0"> : !oq3.float
    // expected-error @below {{'oq3.builtin_call' op 'pow' is not a built-in function from OpenQASM 3.2 on; use 'oq3.binary pow'}}
    %p = oq3.builtin_call pow(%f, %f : !oq3.float, !oq3.float) : !oq3.float
    return
  }
}
