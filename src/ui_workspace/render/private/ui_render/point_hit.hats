(* ---- What is drawn under a point ----------------------------------------------------

   The rows give the node a point is level with (node_covering); the blank space of the pane
   beside that node is at its height too. So each kind that answers a press is asked here for
   the span it is drawn in, once, and a press (opening a link or an embed, ticking a task, the
   image's menu) reads the answer. *)

implement point_on_none() = @{what = PointNothing, node = ~1, at = 0}

fn point_on_node{n,t:nat}{k:nat | k < n}(
    d: !DocOf(n, t),
    what: PointKind,
    k: int(k)
):<!ntm> PointOn = @{what = what, node = k, at = doc_node_start_at(d, k)}

(* The width image node k is drawn in (draw_image_quad): 0 while its file is still asked for. *)
fn image_drawn_width{n,t:nat}{k:nat | k < n}(
    f: !Font,
    r: !Rend,
    d: !DocOf(n, t),
    k: int(k),
    colw: PxNat,
    vault: !Buf,
    cache: &Cache >> _
):<1> PxSumNat = let
    var rel = buf_make(DRAW_NODE_IMAGE_REL_INITIAL_BYTES)
    var full = buf_make(DRAW_NODE_IMAGE_FULL_INITIAL_BYTES)
    var shown: Buf = buf_make(DRAW_NODE_IMAGE_SHOWN_INITIAL_BYTES)
    val ready = resolve_media_path(d, k, vault, cache, rel, full, shown)
    val width = (
        if ready then let
            var iw: ImagePx = 0
            var ih: ImagePx = 0
            val tex = ensure_tex(cache, shown, r, iw, ih)
        in
            if texture_is_valid(tex) then let
                val req = image_requested_size(d, k)
                val fit = image_fit_for(cache, d)
                val size = image_fitted_size(iw, ih, req.w, req.h, colw, fit)
            in
                size.box.w
            end else if ilt(iw, 0) then
                0
            else let
                val msg = missing_image_text(shown)
                val w = missing_image_width(f, r, msg)
                val () = buf_free(msg)
            in
                w
            end
        end else
            0
    ): PxSumNat
    val () = buf_free(rel)
    val () = buf_free(full)
    val () = buf_free(shown)
in
    width
end

(* The block node k the point is level with, when the point is on what is drawn of it; raw: its
   line shows its source, so an image or an embed is not drawn. *)
fn point_on_block{n,t:nat}{k:nat | k < n}(
    f: !Font,
    r: !Rend,
    d: !DocOf(n, t),
    k: int(k),
    raw: bool,
    x: int,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    scroll: DocYD,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> PointOn = let
    val kind = doc_node_kind_at(d, k)
    val colx = doc_text_colx(f, r, d, ox, pw)
in
    if is_kind(kind, KEmbed) then (
        if not(raw) andalso embed_frame_holds{..}{0}(f, r, d, k, ox, pw, colx, x) then
            point_on_node(d, PointEmbed, k)
        else
            point_on_none()
    ) else if is_kind(kind, KImage) then let
        val w = image_drawn_width(f, r, d, k, doc_text_colw(f, r, d, ox, pw), vault, cache)
    in
        if not(raw) andalso ige(x, colx) andalso x < colx + w then
            point_on_node(d, PointImage, k)
        else
            point_on_none()
    end else if is_kind(kind, KTask) then let
        (* the box is drawn in the cells of its three bytes (draw_task_box), on one row *)
        val top = (visual_offset_point(f, d, doc_node_start_at(d, k), colx, oy, scroll, scratch)).y
        val on = span_drawn_at(f, d, k, x, top, colx, oy, scroll, scratch)
    in
        if on.node >= 0 then
            point_on_node(d, PointTask, k)
        else
            point_on_none()
    end else
        point_on_none()
end

implement point_is_image(on) =
    case+ on.what of
    | PointImage() => true
    | PointNothing() => false
    | PointLink() => false
    | PointEmbed() => false
    | PointTask() => false

(* An image drawn over a link's row is on top; a link in a task's row is beside the box. *)
fn point_on_doc{n,t:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(n, t),
    x: int,
    y: int,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    scroll: DocYD,
    lh: PxSumNat,
    viewmode: ViewMode,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> PointOn =
    if not(visual_layout_refresh(f, r, d)) then
        point_on_none()
    else let
        val raw = point_is_raw(d, y, oy, scroll, lh, viewmode)
        val covering = (
            case+ node_covering(d, y, oy, scroll) of
            | ~Some_vt(k) => k
            | ~None_vt() => ~1
        ): int
        val block = (
            case+ node_ix(doc_node_count(d), covering) of
            | @{found = true, at = k} =>
                point_on_block(f, r, d, k, raw, x, ox, oy, pw, scroll, vault, cache, scratch)
            | @{found = false, at = _} => point_on_none()
        ): PointOn
    in
        if point_is_image(block) then
            block
        else let
            val colx = doc_text_colx(f, r, d, ox, pw)
            val under = link_under(f, d, x, y, colx, oy, scroll, lh, scratch)
        in
            if under.node >= 0 then
                point_on_node(d, PointLink, under.node)
            else
                block
        end
    end

fun point_on_m{i:nat} .<i>. (
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    idx: int(i),
    x: int,
    y: int,
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    lh: PxSumNat,
    viewmode: ViewMode,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
):<1> PointOn =
    case+ ts of
    | TNil() => point_on_none()
    | TCons(doc, _, _, scroll, rest) =>
        if idx = 0 then
            point_on_doc(f, r, doc, x, y, ox, oy, pw, scroll, lh, viewmode, vault, cache, scratch)
        else
            point_on_m(f, r, rest, idx - 1, x, y, ox, oy, pw, lh, viewmode, vault, cache, scratch)

implement tabs_point_on(f, r, ts, idx, x, y, ox, oy, pw, lh, viewmode, vault, cache, scratch) = let
    val i = tab_ix(idx)
in
    if i >= 0 then
        point_on_m(f, r, ts, i, x, y, ox, oy, pw, lh, viewmode, vault, cache, scratch)
    else
        point_on_none()
end
