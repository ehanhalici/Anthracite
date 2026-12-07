#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "data_ast/document/doc.sats"

fun kind_name(k: NodeKind): [n:nat] string(n)

fun ast_dump{nD1,tD1:nat}(d: !DocOf(nD1, tD1), dst: &Buf >> _): void

fun kind_is_leaf(k: NodeKind): bool
fun kind_is_block(k: NodeKind): bool
fun kind_is_container(k: NodeKind): bool
