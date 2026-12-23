staload "foundation/work_tally.sats"
staload "data_ast/document/doc.sats"

(* The work done on a document (parses, fold computations, index builds) and what it found wrong,
   kept in the document until it is taken: a layout moves it to the Font it lays out with
   (font_work_add), the shell takes it after a load, and doc_free hands over what is left. *)

fun doc_count{n,t:nat}(d: !DocOf(n, t), k: WorkCount):<!ntm,!wrt> void
(* n more of k; an n of 0 or less adds nothing. *)
fun doc_count_amount{n,t:nat}{a:int}(
    d: !DocOf(n, t),
    k: WorkAmount,
    amount: int(a)
):<!ntm,!wrt> void
fun doc_report{n,t:nat}(d: !DocOf(n, t), x: WorkReport):<!ntm,!wrt> void
(* The work, the document left with none. *)
fun doc_work_take{n,t:nat}(d: !DocOf(n, t)):<!ntm,!wrt> PendingWork
