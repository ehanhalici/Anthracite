staload "effect/need.sats"
staload "data_ast/document/doc.sats"

(* The log of the notes loaded into documents: the core returns how a load ended (doc_load_read,
   doc_load_note) and its caller logs it here. *)

(* The log of a load, and whether the text was installed: DOC load_ok (true), else DOC
   load_failed (false), an invalid note first logged as event=doc_read status=rejected ...
   fallback=note_invalid_utf8; each load counts one PERF_DOCUMENT_LOADS. A note about to be
   edited that is there but was not loaded is reported (doc_load) by the shell and refused, so
   an empty document is never saved over it. *)
fun doc_load_log(path: string, load: !DocLoad):<1> bool
(* The log of a note installed with doc_load_note: DOC load_ok, one PERF_DOCUMENT_LOADS. *)
fun doc_loaded_log(path: string):<1> void
(* The log of an embedded note as it was read, with the same lines. The draw loads it into a document
   later (or never, when it is not drawn any more), and that load is counted by the work tally
   (PERF_DOCUMENT_LOADS, core_runtime/work_publish.dats). *)
fun embedded_note_log(path: string, note: !NoteRead):<1> void
