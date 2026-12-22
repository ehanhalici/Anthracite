staload "effect/need.sats"
staload "data_ast/document/doc.sats"

(* The log of the notes loaded into documents: the core returns how a load ended (doc_load_read,
   doc_load_note) and its caller logs it here. *)

(* The log of a load, and whether the text was installed: DOC load_ok (true), else DOC
   load_failed (false), an invalid note first logged as event=doc_read status=rejected ...
   fallback=note_invalid_utf8; each load counts one PERF_DOCUMENT_LOADS. A note about to be
   edited that is there but was not loaded is reported (doc_load) by the shell and refused, so
   an empty document is never saved over it. The embedded notes are loaded while drawing, in
   the core, and their load is counted at once, so the log stays here. *)
fun doc_load_log(path: string, load: !DocLoad):<1> bool
(* The log of a note installed with doc_load_note: DOC load_ok, one PERF_DOCUMENT_LOADS. *)
fun doc_loaded_log(path: string):<1> void
