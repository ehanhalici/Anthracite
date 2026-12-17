staload "foundation/work_tally.sats"
staload "data_font/resources/font.sats"

(* The work a tally counted, added to the performance counters of the calling thread. *)
fun work_publish(t: WorkTally): void
(* The work counted on f, published and taken from it: called on the thread that owns f. *)
fun font_work_publish(f: !Font): void
fun font_work_publish_slot{b:bool}(slot: !option_vt(Font, b)): void
