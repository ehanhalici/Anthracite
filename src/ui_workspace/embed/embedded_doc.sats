staload "data_ast/document/doc.sats"
staload "effect/need.sats"

(* The identity of an embedded note's source as the shell answered it (NeedSourceStamp):
   the unsaved copy's stamp when there is one, else the file's. An absent source has
   exists=false. *)
typedef EmbedSourceStamp = SourceStamp

fun embedded_source_equal(a: EmbedSourceStamp, b: EmbedSourceStamp):<1> bool
(* The stamp of a source that is not there (also what a stamp not yet answered reads as). *)
fun embedded_source_absent():<> EmbedSourceStamp

(* The embedded note, as the shell read it (NeedNote) and logged it, becomes the document d at this
   nesting level. *)
fun embedded_doc_load(d: &Doc >> Doc, path: string, level: Nat, note: NoteRead):<1> DocLoad
