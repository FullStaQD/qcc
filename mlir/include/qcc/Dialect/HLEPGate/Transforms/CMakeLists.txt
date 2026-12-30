set(LLVM_TARGET_DEFINITIONS Passes.td)
mlir_tablegen(Passes.h.inc -gen-pass-decls -name HLEPGate)
add_mlir_dialect_tablegen_target(QCCHLEPGateTransformsIncGen)

add_qcc_doc(Passes QCCHLEPGateTransforms Dialects/ -gen-pass-doc)
