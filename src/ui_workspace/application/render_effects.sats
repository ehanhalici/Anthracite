(* The shell side of the renderer's requests (ui_workspace/render/ui_render.sats, "The
   frame's answer memo"): the renderer does not read, it asks; these functions answer what it
   asked through the door (ingress_answer) and keep the answers in the render cache's memo.
   The loop is: refresh before a frame, draw, and while the frame made requests, answer them
   and draw it again; after an event, answer what the event asked. *)
staload "mem.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/render/ui_render.sats"

(* Before a frame: an entry the last frame used is asked again (as fresh as a read at the start
   of the frame); one it did not use is dropped. An answered note or file is kept as it is. *)
fun render_refresh(pf: !Ingress | cache: &Cache >> _): void
(* Answers every request nothing answered yet. *)
fun render_answer(pf: !Ingress | cache: &Cache >> _): void
(* true when the frame made requests: they are answered now and the frame is to be drawn again. *)
fun render_settle(pf: !Ingress | cache: &Cache >> _): bool
(* dst gets the vault link rel resolved (os vault_resolve, answered through the door). *)
fun render_resolve(pf: !Ingress | vault: !Buf, rel: !Buf, dst: &Buf >> _): void

(* Where the link of the selected embed goes (cache_embed_navigation); the resolution of the
   link is answered and the link asked once more. *)
fun render_embed_navigation(pf: !Ingress | cache: &Cache >> _, vault: !Buf, path: &Buf >> _, anchor: &Buf >> _): EmbedNavigationKind

(* prepare_document_layout as a frame of the shell makes it: the memo is refreshed, then the layout
   is made again while it made requests (for the callers that lay a document out without
   drawing: the shell's selftests and the test harnesses). *)
fun render_prepare{nD1,tD1:nat}(pf: !Ingress | f: !Font, d: !DocOf(nD1, tD1), cache: &Cache >> _, r: !Rend,
  vault: !Buf, lh: int, width: int, mode: ViewMode): [h:nat] int(h)
