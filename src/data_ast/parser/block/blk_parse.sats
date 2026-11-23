#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "data_ast/document/doc.sats"

fun line_end{nD1,tD1:nat}(d: !DocOf(nD1, tD1), ls: int): int
fun line_next{nD1,tD1:nat}(d: !DocOf(nD1, tD1), ls: int): int
fun indent_cols{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int, cols: &int >> _, next_p: &int >> _): void
fun is_blank{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, le: int): bool

fun blk_parse_until{t:nat}(
  d: &DocText(t) >> DocText(t), from: int, resync: &Buf >> _, nres: int, delta: int, minpos: int, stk: &Buf >> _,
  matched_old: &int >> _
): int

fun ast_parse_all{t:nat}(d: &DocText(t) >> DocText(t)): void

fun ast_reparse_v2{t:nat}(
  d: &DocText(t) >> DocText(t), at: int, oldlen: int, newlen: int
): void
