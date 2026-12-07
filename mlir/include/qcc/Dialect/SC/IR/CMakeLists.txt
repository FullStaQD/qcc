set(LLVM_TARGET_DEFINITIONS SCDialect.td)
mlir_tablegen(SCDialect.h.inc -gen-dialect-decls -dialect=sc)
mlir_tablegen(SCDialect.cpp.inc -gen-dialect-defs -dialect=sc)
add_mlir_dialect_tablegen_target(QCCSCDialectIncGen)

set(LLVM_TARGET_DEFINITIONS SCAttrs.td)
mlir_tablegen(SCAttrs.h.inc -gen-attrdef-decls -attrdefs-dialect=sc)
mlir_tablegen(SCAttrs.cpp.inc -gen-attrdef-defs -attrdefs-dialect=sc)
add_mlir_dialect_tablegen_target(QCCSCAttrsIncGen)

add_qcc_doc(SCAttrs SCDialect Dialects/ -gen-dialect-doc -dialect=sc)
