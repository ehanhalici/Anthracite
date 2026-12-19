staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"

(* The work a tally counted, added to the performance counters of the calling thread. *)
fun work_publish(t: WorkTally):<!ntm,!ref,!wrt> void
(* The reports, logged in their order with the texts their modules logged before. *)
fun work_reports_print{n:nat}(xs: WorkReportList(n)):<1> void
(* The work counted on f, published, and its reports logged, both taken from it: called on the
   thread that owns f. *)
fun font_work_publish(f: !Font):<1> void
fun font_work_publish_slot{b:bool}(slot: !option_vt(Font, b)):<1> void
