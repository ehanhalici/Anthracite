#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "data_ast/document/doc.sats"

fun kind_name(k: NodeKind): string

fun ast_dump{nD1,tD1:nat}(d: !DocOf(nD1, tD1), dst: &Buf >> _): void
