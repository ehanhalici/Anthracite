#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "data_ast/document/doc.sats"

fun fold_range_buf(src: !Buf, st: int, en: int, dst: &Buf >> _, omap: &Buf >> _): void
(* The same fold over an owner indexed by its capacity; the range is proven. *)
fun fold_range_bufn{c,s,e:nat | s <= e; e <= c}(src: !BufN(c), st: int(s), en: int(e), dst: &Buf >> _, omap: &Buf >> _): void
fun fold_range_doc(d: !Doc, st: int, en: int, dst: &Buf >> _, omap: &Buf >> _): void
