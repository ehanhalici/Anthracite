staload "effect/need.sats"

(* The fold structure of a note the shell read (src/main.dats --fold-dump), printed: its lines, then
   every fold toggled and back. *)
fun doc_fold_dump(path: string, note: NoteText):<1> void
