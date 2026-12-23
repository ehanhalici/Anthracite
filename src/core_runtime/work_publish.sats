staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"

(* The work a tally counted, added to the performance counters of the calling thread. *)
fun work_publish(t: WorkTally):<!ntm,!ref,!wrt> void
(* The reports, logged in their order with the texts their modules logged before. *)
fun work_reports_print{n:nat}(xs: WorkReportList(n)):<1> void
(* The work counted on f, published, and its reports logged, both taken from it: called on the
   thread that owns f. *)
fun font_work_publish(f: !Font):<1> void
(* The work an owner handed over (doc_free), counted and logged. *)
fun pending_work_publish(work: PendingWork):<1> void
(* The work done on d since it was last taken: called after a load, since nothing lays out a
   document that is not shown. *)
fun doc_work_publish{n,t:nat}(d: !DocOf(n, t)):<1> void
fun font_work_publish_slot{b:bool}(slot: !option_vt(Font, b)):<1> void
