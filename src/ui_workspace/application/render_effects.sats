(* The shell side of the renderer's requests (ui_workspace/render/ui_render.sats, "The
   frame's answer memo"): the renderer does not read, it asks; these functions answer what it
   asked through the door (ingress_answer) and keep the answers in the render cache's memo.
   The loop is: refresh before a frame, draw, and while the frame made requests, answer them
   and draw it again; after an event, answer what the event asked. *)
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "mem.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/render/ui_render.sats"
staload "ingress/watch.sats"
staload "os/changes.sats"
staload "data_image/image.sats"

(* Before a frame: an entry used since the last refresh is asked again (as fresh as a read at
   the start of the frame); one not used since then is dropped. An answered note or file is kept
   as it is. The shell refreshes only when a watcher told of a change (ensure_index_step.hats,
   frame_answers): the frames in between draw with the answers they have. *)
fun render_refresh(pf: !Ingress | cache: &Cache >> _): void
(* The refresh after a told change: as render_refresh, and an answered note or file that
   nothing has taken yet is read again too, so that its old text is never used. *)
fun render_refresh_changed(pf: !Ingress | cache: &Cache >> _): void
(* After the unsaved copies xs names changed (lost: any of them may have): every entry that
   read one of those notes is asked again, in place. Returns how many were asked. *)
fun render_copies_changed{n:nat}(
    pf: !Ingress | cache: &Cache >> _,
    xs: !Changes(n),
    lost: bool
): [k:nat] int(k)
(* The number of entries the memo holds. *)
fun render_memo_count(cache: &Cache >> _): [k:nat] int(k)
(* The number of embed views the cache holds (at most VIEWS_MAX). *)
fun render_embed_view_count(cache: &Cache >> _): [n:nat | n <= VIEWS_MAX] int(n)
(* Answers every request nothing answered yet. *)
fun render_answer(pf: !Ingress | cache: &Cache >> _): void
(* true when the frame made requests: they are answered now and the frame is to be drawn again. *)
fun render_settle(pf: !Ingress | cache: &Cache >> _): bool

(* Whether a link's resolution told where it goes. LinkUntold: nothing was found and the search could
   not see every directory (logged), so what the link names may be there. *)
datatype LinkAnswer =
    | LinkTold
    | LinkUntold

(* dst gets the vault link rel resolved (os vault_resolve, answered through the door); untouched when
   it is LinkUntold. *)
fun render_resolve(pf: !Ingress | vault: !Buf, rel: !Buf, dst: &Buf >> _): LinkAnswer

(* Where the link of the selected embed goes (cache_embed_navigation); the resolution of the
   link is answered and the link asked once more. *)
fun render_embed_navigation(
    pf: !Ingress | cache: &Cache >> _,
    vault: !Buf,
    path: &Buf >> _,
    anchor: &Buf >> _
): EmbedNavigationKind

(* prepare_document_layout as a frame of the shell makes it: the memo is refreshed, then the layout
   is made again while it made requests (for the callers that lay a document out without
   drawing: the shell's selftests and the test harnesses). The image loads the passes reported
   are logged; the other reports are dropped. *)
fun render_prepare{nD1,tD1:nat}(
    pf: !Ingress | f: !Font,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode
): DocPx

(* The line of an image load (img_load), with the path it was loaded from: the decoder's own
   line of a rejection that has one (on standard output) comes first, then the load's. *)
fun image_outcome_log(o: ImageOutcome, path: string): void
(* The lines of the image self-test's four loads, in the order they were made. *)
fun image_selftest_log(t: ImageSelftest): void
(* What the frame's draws reported (cache_reports_take), logged in the order they were made with
   the texts the draws logged themselves before. *)
fun render_reports_print{n:nat}(xs: RenderReportList(n)): void
