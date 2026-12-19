staload "data_font/text/font_text_draw.sats"

(* A heading node only gives its place: its text is painted by its leaves, like every
   other line, so a heading is drawn once and a link inside it is not painted twice. *)
fn draw_node_heading{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    y: int,
    py: &int >> _,
    pa: &int >> _
):<!ntm,!wrt> void = let
    val () = py := y
    val a = doc_node_start_at(d, i)
    val () = pa := a
in
end

(* An image that is missing or cannot be decoded is named in its box, never
   left as a blank frame. *)
(* The note drawn in place of an image that is not there. *)
fn missing_image_text(shown: !Buf):<1> Buf = let
    var name = buf_make(64)
    val () = base_name(shown, name)
    var msg = buf_make(64)
    val () = buffer_append_string(msg, "[Gorsel bulunamadi: ")
    val () = buffer_append_all(msg, name)
    val () = buf_free(name)
    val () = buffer_append_string(msg, "]")
in
    msg
end

fn missing_image_width(f: !Font, r: !Rend, msg: !Buf):<1> PxSumNat =
    arith_add(font_width_buf(f, r, msg, buf_len(msg)), 16)

fn draw_missing_image(
    f: !Font,
    r: !Rend,
    shown: !Buf,
    colx: TextX,
    y: WindowY,
    dh: WindowH
):<1> void = let
    val msg = missing_image_text(shown)
    val n = buf_len(msg)
    val w = missing_image_width(f, r, msg)
    val bh = max(24, min(dh, 48))
    val () = rend_rect(r, colx, y, w, bh, col_side())
    val () = ui_draw_border(r, colx, y, w, bh, 1, col_line())
    val () = (* the drawn width is not needed here *)
        seen_int(font_draw_buf(f, r, colx + 8, y + 4, msg, n, col_muted()))
in
    buf_free(msg)
end

fn draw_image_quad(
    f: !Font,
    r: !Rend,
    c: &Cache >> _,
    shown: !Buf,
    colw: PxNat,
    colx: TextX,
    y: WindowY,
    h: WindowH,
    req_w: ImageSide,
    req_h: ImageSide,
    fit: ImageFit
):<1> void = let
    var iw: ImagePx = 0
    var ih: ImagePx = 0
    val tex = ensure_tex(c, shown, r, iw, ih)
    val size = image_fitted_size(iw, ih, req_w, req_h, colw, fit)
    val boxed = size.box
    val dw = boxed.w
    val dh = (if h > 0 then h else boxed.h): WindowH
in
    if texture_is_valid(tex) then
        rend_quad(r, tex, ShadeRgba, colx, y, dw, dh, 0.0, 0.0, 1.0, 1.0, col_white())
    (* the image bytes are a request not answered yet: the frame is drawn again with them *)
    else if ilt(iw, 0) then
        ()
    else
        draw_missing_image(f, r, shown, colx, y, dh)
end

fn draw_node_image{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    colw: PxNat,
    colx: TextX,
    y: WindowY,
    h: WindowH,
    vault: !Buf,
    c: &Cache >> _
):<1> void = let
    var rel = buf_make(DRAW_NODE_IMAGE_REL_INITIAL_BYTES)
    var full = buf_make(DRAW_NODE_IMAGE_FULL_INITIAL_BYTES)
    var shown: Buf = buf_make(DRAW_NODE_IMAGE_SHOWN_INITIAL_BYTES)
    val ready = resolve_media_path(d, i, vault, c, rel, full, shown)
    val req = image_requested_size(d, i)
    val fit = image_fit_for(c, d)
    val () =
        if ready then
            draw_image_quad(f, r, c, shown, colw, colx, y, h, req.w, req.h, fit)
        else
            ()
    val () = buf_free(rel)
    val () = buf_free(full)
    val () = buf_free(shown)
in
end

fn draw_embed_bar(r: !Rend, x: int, y: int, h: int):<1> void =
    rend_rect(r, x, y, EMBED_BAR_WIDTH_PIXELS, h, col_accent_hi())

fn draw_missing_embed(f: !Font, r: !Rend, x: BoxX, y: int):<1> void = let
    val () = draw_embed_bar(r, x, y, font_line_h(f))
in
    draw_s(f, r, embed_text_x(f, x), y, "[Icerik bulunamadi]", col_muted())
end

extern fun first_vis_node{nD1,tD1:nat}(d: !DocOf(nD1, tD1), scroll: DocYD):<1> [i:nat] int(i)
(* The document's selection (when the view draws it) and its blocks, rows, images and embeds,
   from the first node in view to the clip's bottom; the caller holds the clip (sel_lines.hats). *)
extern fun draw_read_view{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    view: ReadView,
    selection: ReadSelection,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    viewmode: ViewMode,
    hovy: int
):<1> void
extern fun draw_embed_selection{nD1,tD1,nD2,tD2:nat}(
    f: !Font,
    r: !Rend,
    cache: !Cache,
    parent: !DocOf(nD1, tD1),
    node: int,
    child: !DocOf(nD2, tD2),
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    ph: int,
    scratch: &Buf >> _
):<1> void

(* The embedded note's text in its frame: the reading view (as a tab's page is drawn) of the part
   the embed shows (target), its column colw wide one line height right of the frame's left x,
   the part's first line at y; clipped to the rows of [y, y + height) inside the viewport. level
   is the note's own. *)
fn draw_embed_contents{nD1,tD1:nat}{l:pos | l <= EMBED_LEVEL_MAX}(
    f: !Font,
    r: !Rend,
    child: !DocOf(nD1, tD1),
    level: int(l),
    target: AnchorTarget,
    x: BoxXAt(l - 1),
    y: WindowY,
    width: PxNat,
    colw: PxNat,
    height: WindowH,
    viewport_y: WindowY,
    viewport_h: WindowH,
    lh: PxSumNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
):<1> void = let
    val top = max(y, viewport_y)
    val above = llint_of_int(top) - llint_of_int(y)
    val scroll = doc_line_top(child, doc_line_of(child, target.start)) + above
    (* what is left of the frame and of the viewport from that top down *)
    val room = min(
        llint_of_int(height) - above,
        llint_of_int(viewport_y) + llint_of_int(viewport_h) - llint_of_int(top)
    )
    val view = @{
        level = level,
        x = x,
        y = top,
        w = width,
        (* clamp: an embed outside the viewport has no row in it, and is not drawn *)
        h = max(0, docpx_offset(room, 0LL)),
        scroll = scroll,
        column = @{x = embed_text_x(f, x), w = colw},
        lh = lh
    }: ReadViewAt(l)
in
    if room <= 0LL then
        ()
    else if not(target.found) then
        draw_missing_embed(f, r, x, y)
    else
        draw_read_view(f, r, child, view, ReadSelectionNone(), vault, c, scratch, ViewRead, ~1)
end

fn draw_embedded_doc{nD1,tD1,nD2,tD2:nat}{l:nat | l < EMBED_LEVEL_MAX}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int,
    child: !DocOf(nD2, tD2),
    path: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    box: EmbedBoxAt(l),
    view: ReadViewAt(l),
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
):<1> void = let
    val x = box.x
    val colx = embed_text_x(f, x)
    val width = box.textw
    val child_colw = box.colw
    val above = docpx_offset(llint_of_int(view.y), llint_of_int(box.contenty))
    val previous = work_paint_scope(c, above, view.h)
    val height = prepare_embedded_view(f, child, c, r, vault, path, view.lh, width, scope, anchor)
    val () = work_set_scope(c, previous)
    val target = embedded_target(child, scope, anchor)
    val content_height = embedded_target_height(child, target, view.lh)
    val content_y = box.contenty
    val content_h = max(view.lh, box.h - EMBED_FRAME_PADDING_PIXELS)
    val () = draw_embed_bar(r, x, content_y, min(content_h, max(view.lh, content_height)))
    val () = rend_clip_push(r, x, content_y, box.w, content_h)
    val () = draw_embed_selection(
        f,
        r,
        c,
        parent,
        node,
        child,
        colx,
        content_y,
        doc_line_top(child, doc_line_of(child, target.start)),
        view.lh,
        content_h,
        scratch
    )
    val () = draw_embed_contents(
        f,
        r,
        child,
        view.level + 1,
        target,
        x,
        content_y,
        child_colw,
        width,
        min(content_h, content_height),
        view.y,
        view.h,
        view.lh,
        vault,
        c,
        scratch
    )
    val () = rend_clip_pop(r)
in
    ()
end

fn draw_embedded_path{nD1,tD1:nat}{l:nat | l <= EMBED_LEVEL_MAX}(
    parent: !DocOf(nD1, tD1),
    node: int,
    shown: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    box: EmbedBoxAt(l),
    f: !Font,
    r: !Rend,
    view: ReadViewAt(l),
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
):<1> void =
    case+ embed_source(c, shown, view.level) of
    | ~EmbedTooDeep() => draw_missing_embed(f, r, box.x, box.y)
    (* a source not answered yet is drawn with its answer in the frame drawn again *)
    | ~EmbedPending() => ()
    | ~EmbedMissing() => draw_missing_embed(f, r, box.x, box.y)
    | ~EmbedReady(mt) =>
        case+ embed_take(f, c, shown, mt, view.level + 1) of
        | ~EmbedTaken(child) => let
                val () = draw_embedded_doc(
                    f,
                    r,
                    parent,
                    node,
                    child,
                    shown,
                    anchor,
                    scope,
                    box,
                    view,
                    vault,
                    c,
                    scratch
                )
            in
                save_embed_cache(c, shown, mt, child, box.colw, view.lh)
            end
        | ~EmbedAsked() => ()
        | ~EmbedUnread() => draw_missing_embed(f, r, box.x, box.y)

(* shown is empty while the link's resolution is a request still unanswered. *)
fn resolve_embed_paths{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    i: int,
    vault: !Buf,
    c: &Cache >> _
):<1> @(Buf, Buf, Buf, Buf) = let
    var shown: Buf = buf_make(DRAW_NODE_EMBED_SHOWN_INITIAL_BYTES)
    var rel: Buf = buf_make(DRAW_NODE_EMBED_REL_INITIAL_BYTES)
    var full: Buf = buf_make(DRAW_NODE_EMBED_FULL_INITIAL_BYTES)
    var anchor: Buf = buf_make(DRAW_NODE_EMBED_ANCHOR_INITIAL_BYTES)
    val () = take_path(d, i, rel)
    val () = take_anchor(d, i, anchor)
    val known = memo_resolve(c, vault, rel, full)
    val named = igt(buf_len(full), 0)
    val () =
        if known then (
            if named then
                with_md(full, shown)
            else
                rejected_link_path(vault, shown)
        ) else
            ()
in
    @(shown, rel, full, anchor)
end

fn release_embed_paths(shown: Buf, rel: Buf, full: Buf, anchor: Buf):<1> void = let
    val () = buf_free(rel)
    val () = buf_free(full)
    val () = buf_free(shown)
in
    buf_free(anchor)
end

fn draw_node_embed{nD1,tD1:nat}{ix:nat | ix < nD1}{l:nat | l <= EMBED_LEVEL_MAX}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    view: ReadViewAt(l),
    y: WindowY,
    h: WindowH,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
):<1> void = let
    val box = embed_box{..}{l}(f, r, d, i, view.x, view.w, view.column.x, y, h, view.lh)
    val @(shown, rel, full, anchor) = resolve_embed_paths(d, i, vault, c)
    val scope = embed_scope(d, i)
    val () =
        if igt(buf_len(shown), 0) then
            draw_embedded_path(d, i, shown, anchor, scope, box, f, r, view, vault, c, scratch)
        else
            ()
    val () = release_embed_paths(shown, rel, full, anchor)
in
end
