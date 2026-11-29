staload "data_font/text/font_text_draw.sats"

(* A heading node only places the pen: its text is painted by its leaves, like every
   other line, so a heading is drawn once and a link inside it is not painted twice. *)
fun draw_node_heading{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    colx: int,
    y: int,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): void = let
    val () = py := y
    val a = doc_node_start_at(d, i)
    val () = pa := a
    val () = pen_line := pen_pack(doc_line_of(d, a), 0)
in
    pen_x := colx
end

fun draw_node_box{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind,
    oy: int,
    scroll: int,
    lh: int,
    colx: int,
    y: int,
    h: int,
    scratch: &Buf >> _,
    py: &int >> _,
    pa: &int >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): void = let
    val () = py := y
    val a = doc_node_start_at(d, i)
    val b = doc_node_end_at(d, i)
    val () = pa := a
    val () = pen_line := ~1
    val () = pen_x := colx
in
    if is_kind(k, KCode) orelse is_kind(k, KFm) orelse is_kind(k, KFndef) then
        draw_bytes(f, r, d, a, b, colx, oy, scroll, kind_col(k), scratch)
    else if is_kind(k, KQuote) then
        rend_rect(r, isub(colx, 8), y, 3, imax(h, lh), col_quote())
    else
        ()
end

(* An image that is missing or cannot be decoded is named in its box, never
   left as a blank frame. *)
fun draw_missing_image(f: !Font, r: !Rend, shown: !Buf, colx: int, y: int, dh: int): void = let
    var name = buf_make(64)
    val () = base_name(shown, name)
    var msg = buf_make(64)
    val () = buffer_append_string(msg, "[Gorsel bulunamadi: ")
    val () = buffer_append_all(msg, name)
    val () = buf_free(name)
    val () = buffer_append_string(msg, "]")
    val n = buf_len(msg)
    val w = iadd(font_width_buf(f, r, msg, n), 16)
    val bh = imax(24, imin(dh, 48))
    val () = rend_rect(r, colx, y, w, bh, col_side())
    val () = ui_draw_border(r, colx, y, w, bh, 1, col_line())
    val () = (* the drawn width is not needed here *)
        seen_int(font_draw_buf(f, r, iadd(colx, 8), iadd(y, 4), msg, n, col_muted()))
in
    buf_free(msg)
end

fun draw_image_quad(
    f: !Font,
    r: !Rend,
    c: &Cache >> _,
    shown: !Buf,
    colw: int,
    colx: int,
    y: int,
    h: int,
    req_w: int,
    req_h: int
): void = let
    var iw: int = 0
    var ih: int = 0
    val tex = ensure_tex(c, shown, r, iw, ih)
    val dw = calc_image_dw(iw, req_w, colw)
    val dh = (
        if igt(h, 0) then
            h
        else
            calc_image_dh(ih, iw, req_h, dw)
    )
in
    if texture_is_valid(tex) then
        rend_quad(r, tex, ShadeRgba, colx, y, dw, dh, 0.0, 0.0, 1.0, 1.0, col_white())
    (* the image bytes are a request not answered yet: the frame is drawn again with them *)
    else if ilt(iw, 0) then
        ()
    else
        draw_missing_image(f, r, shown, colx, y, dh)
end

fun draw_image_quad_when(
    ready: bool,
    f: !Font,
    r: !Rend,
    c: &Cache >> _,
    shown: !Buf,
    colw: int,
    colx: int,
    y: int,
    h: int,
    req_w: int,
    req_h: int
): void =
    if ready then
        draw_image_quad(f, r, c, shown, colw, colx, y, h, req_w, req_h)
    else
        ()

fun draw_node_image{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    colw: int,
    colx: int,
    y: int,
    h: int,
    vault: !Buf,
    c: &Cache >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): void = let
    val () = pen_line := ~1
    val () = pen_x := colx
    var rel = buf_make(DRAW_NODE_IMAGE_REL_INITIAL_BYTES)
    var full = buf_make(DRAW_NODE_IMAGE_FULL_INITIAL_BYTES)
    var shown = buf_make(DRAW_NODE_IMAGE_SHOWN_INITIAL_BYTES)
    val ready = resolve_media_path(d, i, vault, c, rel, full, shown)
    val @(req_w, req_h) = image_requested_size(d, i)
    val () = draw_image_quad_when(ready, f, r, c, shown, colw, colx, y, h, req_w, req_h)
    val () = buf_free(rel)
    val () = buf_free(full)
    val () = buf_free(shown)
in
end

fun draw_missing_embed(f: !Font, r: !Rend, x: int, y: int): void = let
    val label = "[Icerik bulunamadi]"
    val tw = font_width(f, r, c_str_ptr(label), c_strlen(label))
    val w = iadd(tw, 16)
    val () = rend_rect(r, x, y, w, 24, col_side())
    val () = ui_draw_border(r, x, y, w, 24, 1, col_line())
in
    draw_s(f, r, iadd(x, 8), iadd(y, 4), label, col_muted())
end

extern fun first_vis_node{nD1,tD1:nat}(d: !DocOf(nD1, tD1), scroll: int): int
extern fun draw_embed_selection{nD1,tD1,nD2,tD2:nat}(
    f: !Font,
    r: !Rend,
    cache: !Cache,
    parent: !DocOf(nD1, tD1),
    node: int,
    child: !DocOf(nD2, tD2),
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    ph: int,
    scratch: &Buf >> _
): void

fun draw_embed_contents{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    child: !DocOf(nD1, tD1),
    target: AnchorTarget,
    x: int,
    y: int,
    width: int,
    height: int,
    viewport_y: int,
    viewport_h: int,
    lh: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): void = let
    val top = imax(y, viewport_y)
    val bottom = imin(iadd(y, height), iadd(viewport_y, viewport_h))
    val scroll = iadd(doc_line_y(child, doc_line_of(child, target.start)), isub(top, y))
    val colx = editor_colx(f, r, x, width)
    var previous_y: int = top
    var previous_offset: int = target.start
in
    if ile(bottom, top) then
        ()
    else if not(target.found) then
        draw_missing_embed(f, r, x, y)
    else if igt(doc_nnodes(child), 0) then
        draw_nodes(
            f,
            r,
            child,
            x,
            top,
            width,
            isub(bottom, top),
            scroll,
            lh,
            vault,
            c,
            scratch,
            first_vis_node(child, scroll),
            previous_y,
            previous_offset,
            ViewRead
        )
    else
        draw_plain_doc(f, r, child, colx, top, width, isub(bottom, top), scroll, lh, scratch)
end

fun draw_embedded_doc{nD1,tD1,nD2,tD2:nat}(
    f: !Font,
    r: !Rend,
    parent: !DocOf(nD1, tD1),
    node: int,
    child: !DocOf(nD2, tD2),
    path: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    child_colw: int,
    x: int,
    y: int,
    w: int,
    h: int,
    viewport_x: int,
    viewport_y: int,
    viewport_w: int,
    viewport_h: int,
    lh: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): void = let
    val colx = editor_colx(f, r, x, child_colw)
    val width =
        if font_text_active(f) then
            imax(1, isub(iadd(x, w), iadd(colx, 16)))
        else
            child_colw
    val previous = work_paint_scope(c, isub(viewport_y, iadd(y, 4)), viewport_h)
    val height = prepare_embedded_view(f, child, c, r, vault, path, lh, width, scope, anchor)
    val () = work_set_scope(c, previous)
    val target = embedded_target(child, scope, anchor)
    val content_height = embedded_target_height(child, target, lh)
    val content_y = iadd(y, 4)
    val content_h = imax(lh, isub(h, 8))
    val () = rend_rect(r, x, y, w, h, col_side())
    val () = ui_draw_border(r, x, y, w, h, 1, col_line())
    val () = rend_clip_push(r, x, content_y, w, content_h)
    val () = draw_embed_selection(
        f,
        r,
        c,
        parent,
        node,
        child,
        colx,
        content_y,
        doc_line_y(child, doc_line_of(child, target.start)),
        lh,
        content_h,
        scratch
    )
    val () = draw_embed_contents(
        f,
        r,
        child,
        target,
        x,
        content_y,
        child_colw,
        imin(content_h, content_height),
        viewport_y,
        viewport_h,
        lh,
        vault,
        c,
        scratch
    )
    val () = rend_clip_pop(r)
in
    ()
end

fun draw_embedded_path{nD1,tD1:nat}(
    parent: !DocOf(nD1, tD1),
    node: int,
    shown: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    level: int,
    child_colw: int,
    f: !Font,
    r: !Rend,
    x: int,
    y: int,
    w: int,
    h: int,
    vx: int,
    vy: int,
    vw: int,
    vh: int,
    lh: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): void =
    if igt(level, MAX_EMBED_DEPTH) then
        draw_missing_embed(f, r, x, y)
    else let
        val p_str = buf_cstr(shown)
        val @(known, mt) = memo_stamp_state(c, shown)
    in
        (* a source not answered yet is drawn with its answer in the frame drawn again *)
        if not(known) then
            ()
        else if not(mt.exists) then
            draw_missing_embed(f, r, x, y)
        else let
            val @(child, is_loaded) = obtain_embed_doc(c, shown, p_str, mt, level)
        in
            if is_loaded then let
                val () = draw_embedded_doc(
                    f,
                    r,
                    parent,
                    node,
                    child,
                    shown,
                    anchor,
                    scope,
                    child_colw,
                    x,
                    y,
                    w,
                    h,
                    vx,
                    vy,
                    vw,
                    vh,
                    lh,
                    vault,
                    c,
                    scratch
                )
                val () = save_embed_cache(c, shown, mt, child, child_colw, lh)
            in
                ()
            end else let
                val pending = memo_note_pending(c, shown)
                val () = doc_free(child)
            in
                if pending then
                    ()
                else
                    draw_missing_embed(f, r, x, y)
            end
        end
    end

(* shown is empty while the link's resolution is a request still unanswered. *)
fun resolve_embed_paths{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    i: int,
    vault: !Buf,
    c: &Cache >> _
): @(Buf, Buf, Buf, Buf) = let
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

fun release_embed_paths(shown: Buf, rel: Buf, full: Buf, anchor: Buf): void = let
    val () = buf_free(rel)
    val () = buf_free(full)
    val () = buf_free(shown)
in
    buf_free(anchor)
end

(* Columns of the leading spaces and tabs of the line holding node i, before
   the node (a tab moves to the next multiple of 4). *)
fun indent_cols_m{k:nat} .<k>. (left: int(k), d: !Doc, p: int, e: int, col: int): int =
    if left = 0 then
        col
    else
        case+ doc_byte_in(d, p, e) of
        | @{found = true, at = b} =>
            if ieq(b, CHAR_SPACE) then
                indent_cols_m(left - 1, d, iadd(p, 1), e, iadd(col, 1))
            else if ieq(b, CHAR_TAB) then
                indent_cols_m(left - 1, d, iadd(p, 1), e, imul(iadd(idiv(col, 4), 1), 4))
            else
                col
        | @{found = false, at = _} => col

fun line_indent_columns{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): int = let
    val st = doc_node_start_at(d, i)
    val ls = doc_line_start(d, doc_line_of(d, st))
    val width = airlock_int(isub(st, ls))
in
    if width > 0 then (
        if ige(ls, 0) then
            indent_cols_m(width, d, ls, st, 0)
        else
            0
    ) else
        0
end

fun draw_node_embed{nD1,tD1:nat}{ix:nat | ix < nD1}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    i: int(ix),
    ox: int,
    oy: int,
    pw: int,
    ph: int,
    scroll: int,
    colx: int,
    y: int,
    h: int,
    lh: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    pen_x: &int >> _,
    pen_line: &int >> _
): void = let
    val () = pen_line := ~1
    val () = pen_x := colx
    val dp = doc_node_depth_at(d, i)
    (* A list item indented by leading whitespace (a tab is 4 columns) draws its
     mark and checkbox that many columns right of its tree depth: the box
     starts after them, not over them. *)
    val indent =
        iadd(imul(dp, 20), imul(line_indent_columns(d, i), font_width(f, r, c_str_ptr(" "), 1)))
    val box_x = iadd(colx, indent)
    val box_y = isub(y, 4)
    val box_h = imax(iadd(lh, 8), h)
    val @(shown, rel, full, anchor) = resolve_embed_paths(d, i, vault, c)
    val level = iadd(doc_embed_level(d), 1)
    val scope = embed_scope(d, i)
    val box_w =
        if font_text_active(f) then
            imax(1, isub(doc_visual_width(d), isub(box_x, colx)))
        else
            embed_box_width(ox, pw, box_x)
    val child_colw =
        if font_text_active(f) then
            box_w
        else
            embed_child_width(column_w(pw))
    val () =
        if igt(buf_len(shown), 0) then
            draw_embedded_path(
                d,
                i,
                shown,
                anchor,
                scope,
                level,
                child_colw,
                f,
                r,
                box_x,
                box_y,
                box_w,
                box_h,
                ox,
                oy,
                pw,
                ph,
                lh,
                vault,
                c,
                scratch
            )
        else
            ()
    val () = release_embed_paths(shown, rel, full, anchor)
in
end
