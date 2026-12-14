set(LLVM_TARGET_DEFINITIONS Passes.td)
mlir_tablegen(Passes.h.inc -gen-pass-decls -name OQ3)
add_mlir_dialect_tablegen_target(QCCOQ3TransformsIncGen)

add_qcc_doc(Passes QCCOQ3Transforms Dialects/ -gen-pass-doc)
