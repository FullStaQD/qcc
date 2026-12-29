// ===----------------------------------------------------------------------===//
//
// Part of the FullStaQD Project, under the Apache License v2.0 with LLVM
// Exceptions.
// See <repo-root>/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
// ===----------------------------------------------------------------------===//
//
// Replaces every `hlepgate` op by the `hlep` ops it denotes (see the pass
// description in Passes.td). The types stay the same, so each op is replaced in
// place; `HLEPEmitter` knows how to write each gate as `hlep` ops.
//
// ===----------------------------------------------------------------------===//

#include "qcc/Dialect/HLEP/IR/HLEP.h"
#include "qcc/Dialect/HLEPGate/IR/HLEPGate.h"
#include "qcc/Dialect/HLEPGate/Transforms/Passes.h" // IWYU pragma: keep

#include "mlir/Dialect/Arith/IR/Arith.h"
#include "mlir/Dialect/SCF/IR/SCF.h"
#include "mlir/IR/Block.h"
#include "mlir/IR/Builders.h"
#include "mlir/IR/BuiltinAttributes.h"
#include "mlir/IR/BuiltinTypes.h"
#include "mlir/IR/Location.h"
#include "mlir/IR/Operation.h"
#include "mlir/IR/Types.h"
#include "mlir/IR/Value.h"
#include "mlir/IR/ValueRange.h"
#include "mlir/Support/LLVM.h"

#include "llvm/ADT/APInt.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/TypeSwitch.h"
#include "llvm/Support/ErrorHandling.h"

#include <cstdint>
#include <numbers>
#include <utility>

namespace qcc {

#define GEN_PASS_DEF_HLEPGATETOHLEP
#include "qcc/Dialect/HLEPGate/Transforms/Passes.h.inc"

using namespace mlir;
namespace gate = qcc::hlepgate;
using qcc::PairGateKind;
using qcc::SingleGateKind;

namespace {

/// Writes the ops of `hlepgate` as `hlep` ops. A qubit is a `!hlep.lin<i1>` value, and every method that acts on
/// qubits returns their new values. The gates are exact, global phase included, so that they can be controlled.
class HLEPEmitter {
public:
  /// Emits the ops before `op`, at its location.
  explicit HLEPEmitter(Operation* op)
      : builder(op), loc(op->getLoc()), qubitType(gate::getQubitType(op->getContext())) {}

  /// The body of a `hlep.lin` op: given the delinearized operands, returns the delinearized and the auxiliary results.
  using LinBody = function_ref<std::pair<SmallVector<Value>, SmallVector<Value>>(ValueRange bits)>;

  /// Builds a `hlep.lin` op that delinearizes `inputs` and has `resultTypes`, with the body `body`.
  SmallVector<Value> lin(ValueRange inputs, TypeRange resultTypes, LinBody body) {
    auto op = hlep::LinOp::create(builder, loc, resultTypes, inputs);
    SmallVector<Type> bitTypes;
    for (Value input : inputs) {
      bitTypes.push_back(cast<hlep::LinType>(input.getType()).getElementType());
    }
    const SmallVector<Location> locs(inputs.size(), loc);
    const OpBuilder::InsertionGuard guard(builder);
    Block* block = builder.createBlock(&op.getBody(), {}, bitTypes, locs);
    auto [delinearized, auxiliary] = body(block->getArguments());
    hlep::OutputOp::create(builder, loc, delinearized, auxiliary);
    return op.getResults();
  }

  /// A fresh qubit in |0⟩.
  Value alloc() {
    return lin({}, qubitType, [&](ValueRange /*bits*/) {
      Value zero = arith::ConstantOp::create(builder, loc, builder.getBoolAttr(false));
      return std::pair{SmallVector<Value>{zero}, SmallVector<Value>{}};
    })[0];
  }

  /// Measures `qubit` in the Z basis. Returns the qubit and the outcome.
  std::pair<Value, Value> measure(Value qubit) {
    SmallVector<Value> results = lin(qubit, {qubitType, builder.getI1Type()}, [&](ValueRange bits) {
      return std::pair{SmallVector<Value>{bits[0]}, SmallVector<Value>{bits[0]}};
    });
    return {results[0], results[1]};
  }

  /// Discards the basis state of `qubit`.
  void sink(Value qubit) {
    lin(qubit, {}, [&](ValueRange /*bits*/) { return std::pair{SmallVector<Value>{}, SmallVector<Value>{}}; });
  }

  /// Splits the register `reg` into its qubits, least-significant bit first.
  SmallVector<Value> split(Value reg) {
    const unsigned width = cast<IntegerType>(cast<hlep::LinType>(reg.getType()).getElementType()).getWidth();
    return lin(reg, SmallVector<Type>(width, qubitType), [&](ValueRange bits) {
      SmallVector<Value> qubits;
      for (unsigned j = 0; j < width; ++j) {
        Value shifted = bits[0];
        if (j > 0) {
          Value amount = arith::ConstantOp::create(builder, loc, builder.getIntegerAttr(bits[0].getType(), j));
          shifted = arith::ShRUIOp::create(builder, loc, bits[0], amount);
        }
        qubits.push_back(width == 1 ? shifted : arith::TruncIOp::create(builder, loc, builder.getI1Type(), shifted));
      }
      return std::pair{qubits, SmallVector<Value>{}};
    });
  }

  /// Joins `qubits` into a register of type `regType`, the first qubit being the least-significant bit.
  Value join(ValueRange qubits, Type regType) {
    Type bitsType = cast<hlep::LinType>(regType).getElementType();
    return lin(qubits, regType, [&](ValueRange bits) {
      Value joined;
      for (auto [j, bit] : llvm::enumerate(bits)) {
        Value part = bits.size() == 1 ? bit : arith::ExtUIOp::create(builder, loc, bitsType, bit);
        if (j > 0) {
          Value amount =
              arith::ConstantOp::create(builder, loc, builder.getIntegerAttr(bitsType, static_cast<int64_t>(j)));
          part = arith::ShLIOp::create(builder, loc, part, amount);
        }
        joined = joined ? arith::OrIOp::create(builder, loc, joined, part) : part;
      }
      if (!joined) {
        joined = arith::ConstantOp::create(builder, loc, builder.getIntegerAttr(bitsType, 0));
      }
      return std::pair{SmallVector<Value>{joined}, SmallVector<Value>{}};
    })[0];
  }

  /// The body of a gate: given the targets, applies the gate to them and returns their new values.
  using GateBody = function_ref<SmallVector<Value>(ValueRange targets)>;

  /// Applies `gate` to `targets`, controlled by `controls`. Returns the controls and the targets.
  SmallVector<Value> controlled(ValueRange controls, ValueRange targets, GateBody body) {
    if (controls.empty()) {
      return body(targets);
    }
    // The first control is delinearized; the gate on the other controls and the targets is applied if it is 1.
    ValueRange inner = controls.drop_front();
    SmallVector<Value> passed(inner);
    passed.append(targets.begin(), targets.end());
    const SmallVector<Type> resultTypes(passed.size() + 1, qubitType);
    return lin(controls.front(), resultTypes, [&](ValueRange bits) {
      const SmallVector<Type> passedTypes(passed.size(), qubitType);
      auto ifOp = scf::IfOp::create(builder, loc, passedTypes, bits[0], /*withElseRegion=*/true);
      const OpBuilder::InsertionGuard guard(builder);
      builder.setInsertionPointToStart(ifOp.thenBlock());
      scf::YieldOp::create(builder, loc, controlled(inner, targets, body));
      builder.setInsertionPointToStart(ifOp.elseBlock());
      scf::YieldOp::create(builder, loc, passed);
      return std::pair{SmallVector<Value>{bits[0]}, SmallVector<Value>(ifOp.getResults())};
    });
  }

  /// Applies the gate `op` as `hlep` ops. Returns the controls and the targets.
  SmallVector<Value> applyGate(gate::GateOpInterface op) {
    ValueRange params = op.getParams();
    SmallVector<Value> controls(op.getControls());
    auto apply = [&](auto body) { return controlled(controls, op.getTargets(), body); };
    return TypeSwitch<Operation*, SmallVector<Value>>(op)
        .Case([&](gate::SingleOp single) {
          return apply([&](ValueRange targets) {
            return SmallVector<Value>{this->single(single.getKind(), params, targets[0])};
          });
        })
        .Case([&](gate::ExtOp ext) {
          return apply(
              [&](ValueRange targets) { return SmallVector<Value>{this->ext(ext.getKind(), params, targets[0])}; });
        })
        .Case([&](gate::PairOp pair) {
          // A controlled pair gate is the single-qubit gate on `rhs`, with `lhs` as the last control.
          if (std::optional<SingleGateKind> kind = getControlledKind(pair.getKind())) {
            controls.push_back(pair.getLhs());
            return controlled(controls, pair.getRhs(), [&](ValueRange targets) {
              if (pair.getKind() == PairGateKind::CP) {
                return SmallVector<Value>{phase(targets[0], params[0])};
              }
              return SmallVector<Value>{single(*kind, params, targets[0])};
            });
          }
          return apply([&](ValueRange targets) { return this->pair(pair.getKind(), params, targets[0], targets[1]); });
        })
        .Default([](Operation* /*op*/) -> SmallVector<Value> { llvm_unreachable("unknown hlepgate gate"); });
  }

private:
  Value constant(double value) { return arith::ConstantOp::create(builder, loc, builder.getF64FloatAttr(value)); }

  /// Multiplies the quantum state by `exp(i * alpha)`.
  void globalPhase(double alpha) { hlep::AddPhaseOp::create(builder, loc, constant(alpha)); }

  Value x(Value qubit) {
    return lin(qubit, qubitType, [&](ValueRange bits) {
      Value one = arith::ConstantOp::create(builder, loc, builder.getBoolAttr(true));
      Value flipped = arith::XOrIOp::create(builder, loc, bits[0], one);
      return std::pair{SmallVector<Value>{flipped}, SmallVector<Value>{}};
    })[0];
  }

  /// Multiplies the |1⟩ state of `qubit` by `exp(i * alpha())`, where `alpha` builds the angle at the phase.
  Value phase(Value qubit, function_ref<Value()> alpha) {
    return lin(qubit, qubitType, [&](ValueRange bits) {
      auto ifOp = scf::IfOp::create(builder, loc, bits[0], /*withElseRegion=*/false);
      const OpBuilder::InsertionGuard guard(builder);
      builder.setInsertionPoint(ifOp.thenBlock()->getTerminator());
      hlep::AddPhaseOp::create(builder, loc, alpha());
      return std::pair{SmallVector<Value>{bits[0]}, SmallVector<Value>{}};
    })[0];
  }
  Value phase(Value qubit, Value alpha) {
    return phase(qubit, [&] { return alpha; });
  }
  /// A constant angle is defined next to the phase, so that it goes away with the `hlep.lin` op.
  Value phase(Value qubit, double alpha) {
    return phase(qubit, [&] { return constant(alpha); });
  }

  Value h(Value qubit) {
    auto xType = hlep::XType::get(builder.getContext(), 1);
    Value inXBasis = lin(qubit, hlep::LinType::get(builder.getContext(), xType), [&](ValueRange bits) {
      Value minus = hlep::ConstantOp::create(builder, loc, xType, xBasisState(xType, /*minus=*/true));
      Value plus = hlep::ConstantOp::create(builder, loc, xType, xBasisState(xType, /*minus=*/false));
      Value selected = arith::SelectOp::create(builder, loc, bits[0], minus, plus);
      return std::pair{SmallVector<Value>{selected}, SmallVector<Value>{}};
    })[0];
    return hlep::BaseChangeOp::create(builder, loc, qubitType, inXBasis);
  }

  /// `y = i * x * z`.
  Value y(Value qubit) {
    Value result = x(phase(qubit, std::numbers::pi));
    globalPhase(std::numbers::pi / 2);
    return result;
  }

  /// Applies `exp(-i * theta / 2 * P)` to `qubit`, where `P` is the Pauli operator `pauli`.
  Value rotation(Value qubit, Value theta, hlep::PauliKind pauli) {
    const hlep::HamiltonianTermHeader header{.coefficient = 0.5, .size = 1};
    const hlep::PauliFactor factor{.kind = pauli, .qubit = 0};
    auto hamiltonian = hlep::HamiltonianAttr::get(builder.getContext(), 1, header, factor);
    return hlep::ExpOp::create(builder, loc, qubitType, theta, hamiltonian, qubit);
  }

  /// The single-qubit gate on `rhs` that the controlled pair gate `kind` controls by `lhs`. `cp` maps to `rz`, but
  /// is a phase.
  static std::optional<SingleGateKind> getControlledKind(PairGateKind kind) {
    switch (kind) {
    case PairGateKind::CX:
      return SingleGateKind::X;
    case PairGateKind::CY:
      return SingleGateKind::Y;
    case PairGateKind::CZ:
      return SingleGateKind::Z;
    case PairGateKind::CP:
    case PairGateKind::CRZ:
      return SingleGateKind::RZ;
    case PairGateKind::SWAP:
    case PairGateKind::iSWAP:
    case PairGateKind::RXX:
    case PairGateKind::RYY:
    case PairGateKind::RZZ:
      return std::nullopt;
    }
    llvm_unreachable("unknown PairGateKind");
  }

  /// The uncontrolled single-qubit gate `kind` with `params` on `qubit`.
  Value single(SingleGateKind kind, ValueRange params, Value qubit) {
    constexpr double pi = std::numbers::pi;
    switch (kind) {
    case SingleGateKind::X:
      return x(qubit);
    case SingleGateKind::Y:
      return y(qubit);
    case SingleGateKind::Z:
      return phase(qubit, pi);
    case SingleGateKind::H:
      return h(qubit);
    case SingleGateKind::S:
      return phase(qubit, pi / 2);
    case SingleGateKind::Sdg:
      return phase(qubit, -pi / 2);
    case SingleGateKind::T:
      return phase(qubit, pi / 4);
    case SingleGateKind::Tdg:
      return phase(qubit, -pi / 4);
    case SingleGateKind::SX:
    case SingleGateKind::SXdg: {
      // sx = exp(i * pi/4) * rx(pi/2), and sxdg its inverse.
      const double sign = kind == SingleGateKind::SX ? 1.0 : -1.0;
      Value result = rotation(qubit, constant(sign * pi / 2), hlep::PauliKind::X);
      globalPhase(sign * pi / 4);
      return result;
    }
    case SingleGateKind::RX:
      return rotation(qubit, params[0], hlep::PauliKind::X);
    case SingleGateKind::RY:
      return rotation(qubit, params[0], hlep::PauliKind::Y);
    case SingleGateKind::RZ:
      return rotation(qubit, params[0], hlep::PauliKind::Z);
    case SingleGateKind::UZXZ:
    case SingleGateKind::UZYZ: {
      // u(z1, a, z2) = rz(z2) * r(a) * rz(z1)
      const hlep::PauliKind middle = kind == SingleGateKind::UZXZ ? hlep::PauliKind::X : hlep::PauliKind::Y;
      Value result = rotation(qubit, params[0], hlep::PauliKind::Z);
      result = rotation(result, params[1], middle);
      return rotation(result, params[2], hlep::PauliKind::Z);
    }
    }
    llvm_unreachable("unknown SingleGateKind");
  }

  /// The uncontrolled extension gate `kind` with `params` on `qubit`.
  Value ext(gate::ExtGateKind kind, ValueRange params, Value qubit) {
    switch (kind) { // NOLINT(readability-trivial-switch): exhaustive over the extension kinds, which may grow
    case gate::ExtGateKind::P:
      return phase(qubit, params[0]);
    }
    llvm_unreachable("unknown ExtGateKind");
  }

  /// The uncontrolled two-qubit gate `kind` with `params` on `lhs` and `rhs`, other than the controlled kinds.
  SmallVector<Value> pair(PairGateKind kind, ValueRange params, Value lhs, Value rhs) {
    switch (kind) {
    case PairGateKind::SWAP:
      return swap(lhs, rhs, /*withPhase=*/false);
    case PairGateKind::iSWAP:
      return swap(lhs, rhs, /*withPhase=*/true);
    case PairGateKind::RXX:
      return pauliPairRotation(lhs, rhs, params[0], hlep::PauliKind::X);
    case PairGateKind::RYY:
      return pauliPairRotation(lhs, rhs, params[0], hlep::PauliKind::Y);
    case PairGateKind::RZZ:
      return pauliPairRotation(lhs, rhs, params[0], hlep::PauliKind::Z);
    case PairGateKind::CX:
    case PairGateKind::CY:
    case PairGateKind::CZ:
    case PairGateKind::CP:
    case PairGateKind::CRZ:
      break;
    }
    llvm_unreachable("controlled pair gates are single-qubit gates under control");
  }

  /// Exchanges the bits of `lhs` and `rhs`. With `withPhase`, multiplies the states where they differ by `i`, which
  /// makes it an `iswap`.
  SmallVector<Value> swap(Value lhs, Value rhs, bool withPhase) {
    return lin({lhs, rhs}, {qubitType, qubitType}, [&](ValueRange bits) {
      if (withPhase) {
        Value differ = arith::XOrIOp::create(builder, loc, bits[0], bits[1]);
        auto ifOp = scf::IfOp::create(builder, loc, differ, /*withElseRegion=*/false);
        const OpBuilder::InsertionGuard guard(builder);
        builder.setInsertionPoint(ifOp.thenBlock()->getTerminator());
        globalPhase(std::numbers::pi / 2);
      }
      return std::pair{SmallVector<Value>{bits[1], bits[0]}, SmallVector<Value>{}};
    });
  }

  /// Applies `exp(-i * theta / 2 * P (x) P)` to `lhs` and `rhs`, where `P` is the Pauli operator `pauli`: `hlep.exp`
  /// on the register of both, `lhs` being bit 0.
  SmallVector<Value> pauliPairRotation(Value lhs, Value rhs, Value theta, hlep::PauliKind pauli) {
    Type regType = hlep::LinType::get(builder.getContext(), builder.getIntegerType(2));
    Value reg = join({lhs, rhs}, regType);
    const hlep::HamiltonianTermHeader header{.coefficient = 0.5, .size = 2};
    const SmallVector<hlep::PauliFactor> factors{{.kind = pauli, .qubit = 0}, {.kind = pauli, .qubit = 1}};
    auto hamiltonian = hlep::HamiltonianAttr::get(builder.getContext(), 2, header, factors);
    return split(hlep::ExpOp::create(builder, loc, regType, theta, hamiltonian, reg));
  }

  /// `+` (or `-`, if `minus`) of the single-symbol X-basis type `xType`.
  hlep::BasisStateAttr xBasisState(hlep::XType xType, bool minus) {
    return hlep::BasisStateAttr::get(builder.getContext(), llvm::APInt(1, minus ? 1 : 0), xType);
  }

  OpBuilder builder;
  Location loc;
  Type qubitType;
};

} // namespace

/// The `hlep` values denoted by the results of `op`.
static SmallVector<Value> emit(Operation* op) {
  HLEPEmitter emitter(op);
  return TypeSwitch<Operation*, SmallVector<Value>>(op)
      .Case([&](gate::AllocOp /*alloc*/) { return SmallVector<Value>{emitter.alloc()}; })
      .Case([&](gate::MeasureOp measure) {
        auto [qubit, outcome] = emitter.measure(measure.getQubit());
        return SmallVector<Value>{qubit, outcome};
      })
      .Case([&](gate::SinkOp sink) {
        emitter.sink(sink.getQubit());
        return SmallVector<Value>{};
      })
      .Case([&](gate::SplitOp split) { return emitter.split(split.getReg()); })
      .Case([&](gate::JoinOp join) {
        return SmallVector<Value>{emitter.join(join.getQubits(), join.getReg().getType())};
      })
      .Case([&](gate::GateOpInterface gateOp) { return emitter.applyGate(gateOp); })
      .Default([](Operation* /*op*/) -> SmallVector<Value> { llvm_unreachable("unknown hlepgate op"); });
}

namespace {

struct HLEPGateToHLEP final : impl::HLEPGateToHLEPBase<HLEPGateToHLEP> {
  using HLEPGateToHLEPBase::HLEPGateToHLEPBase;

protected:
  void runOnOperation() override {
    SmallVector<Operation*> gates;
    getOperation()->walk([&](Operation* op) {
      if (isa<gate::HLEPGateDialect>(op->getDialect())) {
        gates.push_back(op);
      }
    });

    for (Operation* op : gates) {
      op->replaceAllUsesWith(emit(op));
      op->erase();
    }
  }
};

} // namespace
} // namespace qcc
