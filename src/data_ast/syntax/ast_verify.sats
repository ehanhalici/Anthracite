#define ATS_DYNLOADFLAG 0

staload "data_ast/document/doc.sats"

fun ast_verify{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): int
