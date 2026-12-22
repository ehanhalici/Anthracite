(* A note read the way the program reads one (through the door: NeedNote, then
   doc_load_read); the harness opens its own capability for it (tests may). Needs
   data_ast/document/doc.sats staloaded by the includer. *)
staload "effect/need.sats"
staload "core_runtime/document_log.sats"
staload "ingress/ingress.sats"

fun doc_load(d: &Doc >> Doc, path: string): bool = let
    val (pf | ()) = ingress_open()
    val r = answer_note(ingress_answer(pf | NeedNote(need_path(path))))
    prval () = ingress_close(pf)
    val load = doc_load_read(d, path, r)
    val loaded = doc_load_log(path, load)
    val () = doc_load_free(load)
in
    loaded
end
