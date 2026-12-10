(* ---- The note a link names, under the pointer (application link_peek.hats) ----------

   Reading mode shows the note a wiki link or a markdown link names in a box below the link
   when the pointer rests on it. Finding the link reads the document's rows only (no caret
   moves); the note is taken the way an embed is: the link is resolved and the note read
   through the frame's memo (the shell answers), the document taken from the embed cache. The
   preview holds it, laid out once for its box, until it closes; then it goes back. *)
#define PEEK_MISSING_WIDTH 260
#define PEEK_NARROWEST 120
#define PEEK_MARGIN 8
#define PEEK_PAD 8

fun link_spot_none(): LinkSpot = @{kind = LinkSpotNone, node = 0, left = 0, right = 0, top = 0}

(* A link whose target as written is rel names a note: not its own note, not an outside
   address. *)
fun link_spot_named(rel: !Buf, node: int, left: int, right: int, top: int): LinkSpot =
    if ieq(buf_len(rel), 0) orelse embed_external_path(rel) then
        link_spot_none()
    else
        @{kind = LinkSpotNote, node = node, left = left, right = right, top = top}

(* The link a hit inside an embed fell on, read from the cached document it was found in: a wiki
   or markdown link only (not the embed node a click falls back to); its target as written goes
   to rel and anchor. *)
fun embed_spot_take{n:nat} .<n>. (
    cache: !CacheList(n),
    hit: EmbedLinkHit,
    rel: &Buf >> _,
    anchor: &Buf >> _
): bool =
    case+ cache of
    | CNil() => false
    | CWork(s, pins, rest) => embed_spot_take(rest, hit, rel, anchor)
    | CSelection(s, p, rest) => embed_spot_take(rest, hit, rel, anchor)
    | CMemo(m, rest) => embed_spot_take(rest, hit, rel, anchor)
    | CCons(p, t, w, h, rest) => embed_spot_take(rest, hit, rel, anchor)
    | CView(p, s, state, rest) => embed_spot_take(rest, hit, rel, anchor)
    | CEmbed(p, s, d, w, h, rest) =>
        if doc_identity(d) <> hit.child then
            embed_spot_take(rest, hit, rel, anchor)
        else if ine(doc_parse_generation(d), hit.version)
            orelse not(embedded_source_equal(s, hit.source))
        then
            false
        else (
            case+ node_ix(doc_node_count(d), hit.node) of
            | @{found = false, at = _} => false
            | @{found = true, at = k} =>
                if is_link_kind(doc_node_kind_at(d, k)) then let
                    val () = take_path(d, k, rel)
                    val () = take_anchor(d, k, anchor)
                in
                    true
                end else
                    false
        )

(* The link under (x, y) inside the embed the point is on, if it is on one. *)
fun link_spot_embed{n,t:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(n, t),
    x: int,
    y: int,
    ox: int,
    oy: int,
    pw: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _
): LinkSpot =
    case+ node_covering(d, y, oy, scroll) of
    | ~None_vt() => link_spot_none()
    | ~Some_vt(covering) => (
            case+ node_ix(doc_node_count(d), covering) of
            | @{found = false, at = _} => link_spot_none()
            | @{found = true, at = nx} =>
                if is_kind(doc_node_kind_at(d, nx), KEmbed) then let
                    val hit = embed_point_link(
                        f,
                        r,
                        d,
                        nx,
                        x,
                        y,
                        ox,
                        pw,
                        oy,
                        scroll,
                        lh,
                        vault,
                        cache,
                        scratch
                    )
                in
                    if hit.node >= 0 andalso embed_spot_take(cache, hit, rel, anchor) then
                        link_spot_named(rel, hit.node, hit.left, hit.right, hit.top)
                    else
                        link_spot_none()
                end else
                    link_spot_none()
        )

(* The link drawn under (x, y): in the page, or else inside the embed the point is on. *)
fun link_spot_doc{n,t:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(n, t),
    x: int,
    y: int,
    ox: int,
    oy: int,
    pw: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _
): LinkSpot = let
    val colx = doc_text_colx(f, r, d, ox, pw)
    val under = link_under(f, d, x, y, colx, oy, scroll, lh, scratch)
in
    if under.node >= 0 then let
        val () = take_path(d, under.node, rel)
        val () = take_anchor(d, under.node, anchor)
    in
        link_spot_named(rel, under.node, under.left, under.right, under.top)
    end else
        link_spot_embed(f, r, d, x, y, ox, oy, pw, scroll, lh, vault, cache, scratch, rel, anchor)
end

fun link_spot_m{i:nat} .<i>. (
    f: !Font,
    r: !Rend,
    ts: !Tabs,
    idx: int(i),
    x: int,
    y: int,
    ox: int,
    oy: int,
    pw: int,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _
): LinkSpot =
    case+ ts of
    | TNil() => link_spot_none()
    | TCons(doc, _, _, scroll, rest) =>
        if idx = 0 then
            link_spot_doc(
                f,
                r,
                doc,
                x,
                y,
                ox,
                oy,
                pw,
                scroll,
                lh,
                vault,
                cache,
                scratch,
                rel,
                anchor
            )
        else
            link_spot_m(
                f,
                r,
                rest,
                idx - 1,
                x,
                y,
                ox,
                oy,
                pw,
                lh,
                vault,
                cache,
                scratch,
                rel,
                anchor
            )

implement tabs_link_spot(
    f,
    r,
    ts,
    idx,
    x,
    y,
    ox,
    oy,
    pw,
    lh,
    vault,
    cache,
    scratch,
    rel,
    anchor
) = let
    val () = buffer_clear(rel)
    val () = buffer_clear(anchor)
    val i = tab_ix(idx)
in
    if i >= 0 then
        link_spot_m(f, r, ts, i, x, y, ox, oy, pw, lh, vault, cache, scratch, rel, anchor)
    else
        link_spot_none()
end

(* ---- The note ---------------------------------------------------------------------- *)

(* A note is looked for the way an embed is: the link resolved through the frame's memo, the
   source's stamp, then the document from the embed cache or read through the memo. The
   document taken is held by the preview (its pending view in the cache ends here) until the
   preview closes and gives it back (link_peek_release). *)
fun peek_laid_fresh(): PeekLaid =
    @{laid = PeekUnlaid, width = 0, lh = 0, height = 0, limit = 0, scroll = 0}

(* The note at shown, whose source is there: taken from the cache or read through the memo. *)
fun peek_take_source(shown: Buf, stamp: EmbedSourceStamp, c: &Cache >> _): PeekNote = let
    val @(child, loaded) = obtain_embed_doc(c, shown, buf_cstr(shown), stamp, 1)
in
    if loaded then let
        val () = cache_view_end_at(c, shown)
    in
        PeekNoteHeld(child, shown, stamp, peek_laid_fresh())
    end else let
        val pending = memo_note_pending(c, shown)
        val () = doc_free(child)
        val () = buf_free(shown)
    in
        if pending then
            PeekNoteNone()
        else
            PeekNoteMissing()
    end
end

(* The resolved path of the link: its source's stamp says whether the note is there. *)
fun peek_take_resolved(full: !Buf, c: &Cache >> _): PeekNote = let
    var path: Buf = buf_make(buf_len(full))
    val () = with_md(full, path)
    val shown = path
    val @(known, stamp) = memo_stamp_state(c, shown)
in
    if not(known) then let
        val () = buf_free(shown)
    in
        PeekNoteNone()
    end else if not(stamp.exists) then let
        val () = buf_free(shown)
    in
        PeekNoteMissing()
    end else
        peek_take_source(shown, stamp, c)
end

(* The link resolved through the memo; a link that may not be used resolves to no path: it
   names no note. *)
fun peek_take(rel: !Buf, vault: !Buf, c: &Cache >> _): PeekNote = let
    var full: Buf = buf_make(64)
    val known = memo_resolve(c, vault, rel, full)
    val note = (
        if not(known) then
            PeekNoteNone()
        else if ieq(buf_len(full), 0) then
            PeekNoteMissing()
        else
            peek_take_resolved(full, c)
    ): PeekNote
    val () = buf_free(full)
in
    note
end

fun peek_note_none(note: !PeekNote): bool =
    case+ note of
    | PeekNoteNone() => true
    | PeekNoteMissing() => false
    | PeekNoteHeld(_, _, _, _) => false

(* A note not looked for yet is looked for (the frames until the request is answered too). *)
fun peek_note_look(rel: !Buf, vault: !Buf, note: &PeekNote >> _, c: &Cache >> _): void =
    if peek_note_none(note) then let
        val old = note
        val () = note := peek_take(rel, vault, c)
    in
        link_peek_note_free(old)
    end else
        ()

implement link_peek_release(c, note) =
    case+ note of
    | ~PeekNoteNone() => ()
    | ~PeekNoteMissing() => ()
    | ~PeekNoteHeld(child, shown, stamp, laid) => let
            val () = save_embed_cache(c, shown, stamp, child, laid.width, laid.lh)
        in
            buf_free(shown)
        end

implement link_peek_note_free(note) =
    case+ note of
    | ~PeekNoteNone() => ()
    | ~PeekNoteMissing() => ()
    | ~PeekNoteHeld(child, shown, _, _) => let
            val () = doc_free(child)
        in
            buf_free(shown)
        end

(* ---- Scrolling -------------------------------------------------------------------- *)

(* step pixels up or down from scroll, inside 0..limit. Down, scroll + step is written as
   limit - ((limit - scroll) - step), whose every step is a difference of naturals. *)
fun peek_scroll_to{s,l,k:nat}(scroll: int(s), limit: int(l), way: PeekWay, step: int(k)): Nat =
    case+ way of
    | PeekWayUp() => if step >= scroll then 0 else scroll - step
    | PeekWayDown() =>
        if scroll >= limit then
            limit
        else let
            val room = limit - scroll
        in
            if step >= room then
                limit
            else
                limit - (room - step)
        end

implement link_peek_scroll(note, way, step) =
    case+ note of
    | PeekNoteNone() => ()
    | PeekNoteMissing() => ()
    | @PeekNoteHeld(_, _, _, laid) => let
            val () = laid.scroll := peek_scroll_to(laid.scroll, laid.limit, way, step)
            prval () = fold@(note)
        in
        end

implement link_peek_scrolled(note) =
    case+ note of
    | PeekNoteNone() => 0
    | PeekNoteMissing() => 0
    | PeekNoteHeld(_, _, _, laid) => laid.scroll

implement link_peek_laid_width(note) =
    case+ note of
    | PeekNoteNone() => 0
    | PeekNoteMissing() => 0
    | PeekNoteHeld(child, _, _, _) => doc_visual_width(child)

(* ---- The box ---------------------------------------------------------------------- *)

fun peek_nothing(): PeekFrame = @{drawn = PeekNothing, x = 0, y = 0, w = 0, h = 0}

(* The box's left: a little left of the pointer, kept inside the window. *)
fun peek_left{bw:nat | bw <= PX_MAX}(x: Px, bw: int(bw), w: PxPos): Px = let
    val want = x - PEEK_PAD
    val most = w - bw - PEEK_MARGIN
in
    if want <= most then
        (if want >= PEEK_MARGIN then want else PEEK_MARGIN)
    else if most >= PEEK_MARGIN then
        most
    else
        PEEK_MARGIN
end

(* A top inside the window: from the margin down to the window's height. *)
typedef PeekTop = [v:int | PEEK_MARGIN <= v; v <= PX_MAX] int(v)

fun peek_top_above{bh:nat | bh <= PX_SUM_MAX}(above: PxSum, bh: int(bh), h: PxPos): PeekTop =
    if above <= h then (
        if above - bh >= PEEK_MARGIN then
            above - bh
        else
            PEEK_MARGIN
    ) else
        PEEK_MARGIN

(* The box's top: below the link, or above it when the window ends first; inside the window. *)
fun peek_top{bh:nat | bh <= PX_SUM_MAX}(
    below: PxSum,
    above: PxSum,
    bh: int(bh),
    h: PxPos
): PeekTop =
    if below >= PEEK_MARGIN then (
        if below + bh <= h - PEEK_MARGIN then
            below
        else
            peek_top_above(above, bh, h)
    ) else
        peek_top_above(above, bh, h)

(* The box's width: the text column of look.columns zero advances (measure_cols_w, the width
   editor_colw gives a document's column) with the embed's margins around it (embed_text_width
   takes them off again), narrowed to the window's room. *)
fun peek_width{rm:nat}(
    f: !Font,
    r: !Rend,
    columns: TextColumns,
    lh: PxNat,
    room: int(rm)
): [v:nat | v <= rm] int(v) = let
    val want = measure_cols_w(f, r, columns) + (lh + EMBED_RIGHT_PADDING_PIXELS)
in
    if want <= room then want else room
end

(* A link whose note is not there: a small box that says so. *)
fun peek_missing{bw:nat | bw <= PX_MAX}(
    f: !Font,
    r: !Rend,
    at: PeekPlace,
    room: int(bw)
): PeekFrame = let
    val bw = (
        if room <= PEEK_MISSING_WIDTH then
            room
        else
            PEEK_MISSING_WIDTH
    ): [v:nat | v <= PX_MAX] int(v)
    val bh = at.lh + 2 * PEEK_PAD
    val bx = peek_left(at.x, bw, at.w)
    val by = peek_top(at.below, at.above, bh, at.h)
    val () = ui_pane_begin(r, bx, by, bw, bh, col_bg())
    val () = rend_clip_push(r, bx, by, bw, bh)
    val () = draw_s(f, r, bx + 2 * PEEK_PAD, by + PEEK_PAD, "Not bulunamadı", col_muted())
    val () = rend_clip_pop(r)
in
    @{drawn = PeekBox, x = bx, y = by, w = bw, h = bh}
end

(* The y of the line the anchor names, 0 for none (the note is shown from its top). *)
fun peek_anchor_y{nD1,tD1:nat}(child: !DocOf(nD1, tD1), anchor: !Buf): Nat =
    if ieq(buf_len(anchor), 0) then
        0
    else let
        val target = doc_resolve_anchor(child, anchor)
    in
        if target.found then
            doc_line_y(child, doc_line_of(child, target.start))
        else
            0
    end

fun peek_laid_at(laid: &PeekLaid, width: int, lh: PxNat): bool =
    case+ laid.laid of
    | PeekUnlaid() => false
    | PeekLaidOut() => ieq(laid.width, width) andalso ieq(laid.lh, lh)

(* The whole note laid out at width (once; again only when the width or the line height
   changed). The first layout scrolls the line the anchor names to the box's top. False while
   the layout waits for work this pass had no share left for. *)
fun peek_lay_out{nD1,tD1:nat}{wd:pos}(
    f: !Font,
    r: !Rend,
    child: !DocOf(nD1, tD1),
    shown: !Buf,
    anchor: !Buf,
    laid: &PeekLaid >> _,
    width: int(wd),
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _
): bool =
    if peek_laid_at(laid, width, lh) then
        true
    else let
        val height =
            prepare_embedded_view(f, child, c, r, vault, shown, lh, width, EmbedWhole(), anchor)
    in
        if height < 0 then
            false
        else let
            val () =
                case+ laid.laid of
                | PeekUnlaid() => laid.scroll := peek_anchor_y(child, anchor)
                | PeekLaidOut() => ()
            val () = laid.laid := PeekLaidOut
            val () = laid.width := width
            val () = laid.lh := lh
        in
            laid.height := height;
            true
        end
    end

(* The text's height inside the box: the note's, at most look.lines rows, at most the window's
   room (0 when the window has none). *)
fun peek_inner_h{ht:nat}(
    height: int(ht),
    at: PeekPlace,
    look: PeekLook
): [v:nat | v <= ht; v <= PX_MAX - 2 * PEEK_PAD] int(v) = let
    val (pf | rows) = arith_mul_bounded{PEEK_LINES_MAX,PX_MAX}(look.lines, at.lh)
    prval () = arith_mul_nat_bound{PEEK_LINES_MAX,PX_MAX}(pf)
    val avail = at.h - 2 * (PEEK_MARGIN + PEEK_PAD)
    val room = (if avail >= 0 then avail else 0): [v:nat | v <= PX_MAX - 2 * PEEK_PAD] int(v)
    val most = (if rows <= room then rows else room): [v:nat | v <= PX_MAX - 2 * PEEK_PAD] int(v)
in
    if height <= most then height else most
end

(* The laid out note in its box: as high as its text, at most the rows chosen; its text scrolled
   up by the held scroll, which the drawing keeps inside the text's range. *)
fun peek_held_box{nD1,tD1:nat}{bw:nat | bw <= PX_MAX}(
    f: !Font,
    r: !Rend,
    child: !DocOf(nD1, tD1),
    anchor: !Buf,
    laid: &PeekLaid >> _,
    at: PeekPlace,
    look: PeekLook,
    bw: int(bw),
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): PeekFrame = let
    val height = laid.height
    val inner = peek_inner_h(height, at, look)
    (* the text a box shorter than the note leaves below it *)
    val limit = height - inner
    (* a scroll past the text's end (a wider window, a shorter layout) stops at its end *)
    val held = laid.scroll
    val scroll = (if held <= limit then held else limit): Nat
    val () = laid.limit := limit
    val () = laid.scroll := scroll
    val bh = inner + 2 * PEEK_PAD
    val bx = peek_left(at.x, bw, at.w)
    val by = peek_top(at.below, at.above, bh, at.h)
    val () = ui_pane_begin(r, bx, by, bw, bh, col_bg())
    val top = by + PEEK_PAD
    val () = rend_clip_push(r, bx, top, bw, inner)
    val target = embedded_target(child, EmbedWhole(), anchor)
    val () = draw_embed_contents(
        f,
        r,
        child,
        target,
        bx,
        top - scroll,
        bw,
        height,
        top,
        inner,
        at.lh,
        vault,
        c,
        scratch
    )
    val () = rend_clip_pop(r)
in
    @{drawn = PeekBox, x = bx, y = by, w = bw, h = bh}
end

(* The note as looked for: nothing yet, the small box, or the held note laid out and drawn. *)
fun peek_note_box{bw:nat | bw <= PX_MAX}(
    f: !Font,
    r: !Rend,
    anchor: !Buf,
    note: &PeekNote >> _,
    at: PeekPlace,
    look: PeekLook,
    room: int(bw),
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): PeekFrame =
    case+ note of
    | PeekNoteNone() => peek_nothing()
    | PeekNoteMissing() => peek_missing(f, r, at, room)
    | @PeekNoteHeld(child, shown, _, laid) => let
            val bw = peek_width(f, r, look.columns, at.lh, room)
            val width = embed_text_width(f, r, bw)
            val ready = peek_lay_out(f, r, child, shown, anchor, laid, width, at.lh, vault, c)
            val frame =
                if ready then
                    peek_held_box(f, r, child, anchor, laid, at, look, bw, vault, c, scratch)
                else
                    peek_nothing()
            prval () = fold@(note)
        in
            frame
        end

implement draw_link_peek(f, r, rel, anchor, note, at, look, vault, c, scratch) = let
    val room = at.w - 2 * PEEK_MARGIN
in
    if room < PEEK_NARROWEST then
        peek_nothing()
    else let
        val () = peek_note_look(rel, vault, note, c)
    in
        peek_note_box(f, r, anchor, note, at, look, room, vault, c, scratch)
    end
end
