#define ATS_DYNLOADFLAG 0

staload "data_ast/document/doc.sats"

(* 0 when every invariant I1..I8 holds (or the document is empty), otherwise the
   number 1..8 of the first violated invariant. *)
fun ast_verify{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [r:nat | r <= 8] int(r)
