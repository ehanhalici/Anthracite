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
    @{
        laid = PeekUnlaid,
        width = 0,
        lh = 0,
        most = 0,
        height = 0,
        limit = 0,
        scroll = 0,
        tallest = 0
    }

fun peek_fit_fresh(): PeekFit = @{column = 0, most = 0, box = 0}

(* The note at shown, whose source is there: taken from the cache or read through the memo. *)
fun peek_take_source(shown: Buf, stamp: EmbedSourceStamp, c: &Cache >> _): PeekNote = let
    val @(child, loaded) = obtain_embed_doc(c, shown, buf_cstr(shown), stamp, 1)
in
    if loaded then let
        val () = cache_view_end_at(c, shown)
        (* the box's selection starts empty (link_peek_select) *)
        val () = doc_set_caret_move(child, 0)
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

(* The image at shown, which the link rel names: a one-line note of the preview's own that
   embeds it (![[rel]], resolved again as the link was), so the image is read, cached, laid out
   and drawn by the embeds' own path. The note is not the embed cache's. *)
fun peek_take_image(rel: !Buf, shown: Buf): PeekNote = let
    var text = buf_make(arith_add(buf_len(rel), 8))
    val () = buffer_append_string(text, "![[")
    val () = buffer_append_all(text, rel)
    val () = buffer_append_string(text, "]]\n")
    var image: Doc = doc_open()
    val () = doc_set_embed_level(image, 1)
    val n = buf_len(text)
    val () = doc_insert_buf(image, text, n)
    val () = buf_free(text)
in
    PeekNoteImage(image, shown, peek_laid_fresh(), peek_fit_fresh())
end

(* The resolved path of the link: its source's stamp says whether the note (or image) is there. *)
fun peek_take_resolved(rel: !Buf, full: !Buf, c: &Cache >> _): PeekNote = let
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
    end else if is_image_path(shown) then
        peek_take_image(rel, shown)
    else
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
            peek_take_resolved(rel, full, c)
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
    | PeekNoteImage(_, _, _, _) => false

(* A note not looked for yet is looked for (the frames until the request is answered too). *)
fun peek_note_look(rel: !Buf, vault: !Buf, note: &PeekNote >> _, c: &Cache >> _): void =
    if peek_note_none(note) then let
        val old = note
        val () = note := peek_take(rel, vault, c)
    in
        link_peek_note_free(old)
    end else
        ()

fun peek_images_release{nD1,tD1:nat}(child: !DocOf(nD1, tD1), laid: PeekLaid): void =
    if igt(laid.tallest, laid.most) then
        doc_bump_ver(child)
    else
        ()

implement link_peek_release(c, note) =
    case+ note of
    | ~PeekNoteNone() => ()
    | ~PeekNoteMissing() => ()
    | ~PeekNoteHeld(child, shown, stamp, laid) => let
            (* the box's selection does not go back with the note *)
            val () = doc_set_caret_move(child, 0)
            (* a layout with images fitted to the box is not the page's: the next layout binds
               them at their column again and no view of it is restored *)
            val () = peek_images_release(child, laid)
            val () = save_embed_cache(c, shown, stamp, child, laid.width, laid.lh)
        in
            buf_free(shown)
        end
    | ~PeekNoteImage(image, shown, _, _) => let
            val () = doc_free(image)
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
    | ~PeekNoteImage(image, shown, _, _) => let
            val () = doc_free(image)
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

fun peek_laid_scroll(laid: &PeekLaid >> _, way: PeekWay, step: Nat): void =
    laid.scroll := peek_scroll_to(laid.scroll, laid.limit, way, step)

implement link_peek_scroll(note, way, step) =
    case+ note of
    | PeekNoteNone() => ()
    | PeekNoteMissing() => ()
    | @PeekNoteHeld(_, _, _, laid) => let
            val () = peek_laid_scroll(laid, way, step)
            prval () = fold@(note)
        in
        end
    | @PeekNoteImage(_, _, laid, _) => let
            val () = peek_laid_scroll(laid, way, step)
            prval () = fold@(note)
        in
        end

implement link_peek_scrolled(note) =
    case+ note of
    | PeekNoteNone() => 0
    | PeekNoteMissing() => 0
    | PeekNoteHeld(_, _, _, laid) => laid.scroll
    | PeekNoteImage(_, _, laid, _) => laid.scroll

implement link_peek_laid_width(note) =
    case+ note of
    | PeekNoteNone() => 0
    | PeekNoteMissing() => 0
    | PeekNoteHeld(child, _, _, _) => doc_visual_width(child)
    | PeekNoteImage(image, _, _, _) => doc_visual_width(image)

(* ---- Selecting in the box, copying, its links --------------------------------------- *)

(* The held note's caret and anchor differ: something is selected in the box. *)
fun peek_doc_selected{nD1,tD1:nat}(child: !DocOf(nD1, tD1)): bool =
    ine(doc_caret(child), doc_anchor(child))

(* Where the held note's text was drawn in the box drawn last: its column's left, its top
   (below the box's pad), how far it is scrolled up and its line height. *)
typedef PeekText = @{
    colx = int,
    top = int,
    scroll = int,
    lh = int
}

fun peek_text_at(f: !Font, box: PeekFrame, laid: PeekLaid): PeekText =
    @{colx = embed_text_x(f, box.x), top = box.y + PEEK_PAD, scroll = laid.scroll, lh = laid.lh}

(* The caret moved to the offset under (x, y), the selection extended to it, or the word
   there selected (the caret alone where there is no word). *)
fun peek_doc_select{nD1,tD1:nat}(
    f: !Font,
    child: !DocOf(nD1, tD1),
    at: PeekText,
    x: int,
    y: int,
    how: PeekSelect,
    scratch: &Buf >> _
): Nat = let
    val offset = visual_click_source(f, child, x, y, at.colx, at.top, at.scroll, at.lh, scratch)
    val () =
        case+ how of
        | PeekSelectAt() => doc_set_caret_move(child, offset)
        | PeekSelectExtend() => doc_set_caret_extend(child, offset)
        | PeekSelectWord() =>
            if doc_select_word_at(child, offset) then
                ()
            else
                doc_set_caret_move(child, offset)
in
    offset
end

implement link_peek_select(f, note, box, x, y, how, scratch) =
    case+ note of
    | PeekNoteHeld(child, _, _, laid) =>
        peek_doc_select(f, child, peek_text_at(f, box, laid), x, y, how, scratch)
    | PeekNoteImage(_, _, _, _) => 0
    | PeekNoteNone() => 0
    | PeekNoteMissing() => 0

implement link_peek_selected(note) =
    case+ note of
    | PeekNoteHeld(child, _, _, _) => peek_doc_selected(child)
    | PeekNoteImage(_, _, _, _) => false
    | PeekNoteNone() => false
    | PeekNoteMissing() => false

(* The selected bytes of the held note's text, as the editor copies a selection: dst becomes
   them; false (dst untouched) when nothing is selected. *)
fun peek_doc_copy{nD1,tD1:nat}(child: !DocOf(nD1, tD1), dst: &Buf >> _): bool = let
    val a = doc_anchor(child)
    val c = doc_caret(child)
    val n = doc_text_len(child)
    var out: Buf = buf_make(n + 1)
    val room = buf_cap(out)
    val got = doc_slice_buf(child, imin(a, c), imax(a, c), out, room)
    val () = buf_extend(out, got)
    val copied = got > 0
    val () =
        if copied then let
            val () = buffer_clear(dst)
        in
            buffer_append_all(dst, out)
        end else
            ()
    val () = buf_free(out)
in
    copied
end

implement link_peek_copy(note, dst) =
    case+ note of
    | PeekNoteHeld(child, _, _, _) => peek_doc_copy(child, dst)
    | PeekNoteImage(_, _, _, _) => false
    | PeekNoteNone() => false
    | PeekNoteMissing() => false

(* The link of the held note drawn under (x, y), found as a reading-mode click finds it
   (link_under): where it goes, resolved against the note's own path as a link inside an embed
   is (embed_link_finish); its anchor to anchor. *)
fun peek_doc_link{nD1,tD1:nat}(
    f: !Font,
    child: !DocOf(nD1, tD1),
    shown: !Buf,
    at: PeekText,
    x: int,
    y: int,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _,
    path: &Buf >> _,
    anchor: &Buf >> _
): EmbedNavigationKind = let
    val under = link_under(f, child, x, y, at.colx, at.top, at.scroll, at.lh, scratch)
in
    if under.node >= 0 then let
        var relative: Buf = buf_make(0)
        val () = take_path(child, under.node, relative)
        val () = buffer_clear(anchor)
        val () = take_anchor(child, under.node, anchor)
        val kind = embed_link_finish(c, shown, relative, vault, path)
        val () = buf_free(relative)
    in
        kind
    end else
        EmbedNavigationNone()
end

implement link_peek_link(f, note, box, x, y, vault, c, scratch, path, anchor) =
    case+ note of
    | PeekNoteHeld(child, shown, _, laid) => peek_doc_link(
            f,
            child,
            shown,
            peek_text_at(f, box, laid),
            x,
            y,
            vault,
            c,
            scratch,
            path,
            anchor
        )
    | PeekNoteImage(_, _, _, _) => EmbedNavigationNone()
    | PeekNoteNone() => EmbedNavigationNone()
    | PeekNoteMissing() => EmbedNavigationNone()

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

(* The preview's text column: exactly columns zero advances (the advance measure_cols_w counts
   a document's column in, without its floor: a narrow choice stays narrow). The bound of
   PeekColumns keeps the product inside an int. *)
typedef PeekColsW = [w:nat | w <= PEEK_COLUMNS_MAX * PX_MAX] int(w)

fun peek_cols_w(f: !Font, r: !Rend, columns: PeekColumns): PeekColsW = let
    val (pf | span) = arith_mul_bounded{PX_MAX,PEEK_COLUMNS_MAX}(zero_advance(f, r), columns)
    prval () = arith_mul_nat_bound{PX_MAX,PEEK_COLUMNS_MAX}(pf)
in
    span
end

(* The box's width: the text column of look.columns zero advances (peek_cols_w) with the
   embed's margins around it (embed_text_width takes them off again), narrowed to the window's
   room. *)
fun peek_width{rm:nat}(
    f: !Font,
    r: !Rend,
    columns: PeekColumns,
    lh: PxNat,
    room: int(rm)
): [v:nat | v <= rm] int(v) = let
    val want = peek_cols_w(f, r, columns) + (lh + EMBED_RIGHT_PADDING_PIXELS)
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

(* The images were fitted to most as to the cap the layout was made at: the same cap, or one no
   image of the note reaches, neither then nor now. *)
fun peek_laid_most(laid: &PeekLaid, most: PxNat): bool =
    ieq(laid.most, most) orelse (ile(laid.tallest, most) andalso ile(laid.tallest, laid.most))

(* The layout is at this width and line height, its images fitted as to most. *)
fun peek_laid_same(laid: &PeekLaid, width: int, lh: PxNat, most: PxNat): bool =
    ieq(laid.width, width) andalso ieq(laid.lh, lh) andalso peek_laid_most(laid, most)

(* The layout at this width, line height and highest inner height is final: nothing is laid out
   again. *)
fun peek_laid_settled(laid: &PeekLaid, width: int, lh: PxNat, most: PxNat): bool =
    case+ laid.laid of
    | PeekUnlaid() => false
    | PeekSettling() => false
    | PeekSettled() => peek_laid_same(laid, width, lh, most)

(* A layout at this width, line height and highest inner height may be drawn (while it is laid
   out again). *)
fun peek_laid_drawable(laid: &PeekLaid, width: int, lh: PxNat, most: PxNat): bool =
    case+ laid.laid of
    | PeekUnlaid() => false
    | PeekSettling() => peek_laid_same(laid, width, lh, most)
    | PeekSettled() => peek_laid_same(laid, width, lh, most)

(* The note's height to the bottom of its last line of text, at most the layout's height: an
   empty line after the text's last line break is not shown below it. *)
fun peek_content_h{nD1,tD1:nat}{ht:nat}(
    child: !DocOf(nD1, tD1),
    height: int(ht)
): [v:nat | v <= ht] int(v) = let
    val n = doc_text_len(child)
in
    if n <= 0 then
        height
    else let
        val last = doc_line_of(child, n - 1)
        val y = doc_line_y(child, last)
        val step = doc_line_step(child, last)
    in
        if y >= height then
            height
        else let
            val room = height - y
        in
            if step >= room then
                height
            else
                height - (room - step)
        end
    end
end

(* A layout of height done now: settled when it agrees with the one before at this width and
   the memo has nothing left asked (an image, an embedded note); else it is laid out again when
   the frame is drawn again: with the answers to what was asked, or, when nothing was, in the
   frame that follows at once. Before it settles the line the anchor names is kept at the box's
   top. *)
fun peek_laid_record{nD1,tD1:nat}{wd:pos}{ht:nat}(
    child: !DocOf(nD1, tD1),
    anchor: !Buf,
    laid: &PeekLaid >> _,
    width: int(wd),
    lh: PxNat,
    most: PxNat,
    height: int(ht),
    c: &Cache >> _
): void = let
    val asked = cache_memo_unanswered(c)
    val settled =
        peek_laid_drawable(laid, width, lh, most)
            andalso ieq(laid.height, height)
            andalso not(asked)
    val () =
        case+ laid.laid of
        | PeekUnlaid() => laid.scroll := peek_anchor_y(child, anchor)
        | PeekSettling() => laid.scroll := peek_anchor_y(child, anchor)
        | PeekSettled() => ()
    val () = laid.width := width
    val () = laid.lh := lh
    val () = laid.most := most
    val () = laid.height := height
in
    if settled then
        laid.laid := PeekSettled
    else let
        val () = laid.laid := PeekSettling
    in
        if asked then () else cache_work_mark_pending(c)
    end
end

(* The whole note laid out at width: each frame until its layout settles, then again only when
   the width, the line height or the highest inner height (most: the held note's images are
   fitted to it) changes. False when there is no layout at this width to draw (the layout waits
   for work this pass had no share left for). *)
fun peek_lay_out{nD1,tD1:nat}{wd:pos}(
    f: !Font,
    r: !Rend,
    child: !DocOf(nD1, tD1),
    shown: !Buf,
    anchor: !Buf,
    laid: &PeekLaid >> _,
    width: int(wd),
    lh: PxNat,
    most: PxNat,
    vault: !Buf,
    c: &Cache >> _
): bool =
    if peek_laid_settled(laid, width, lh, most) then
        true
    else let
        val height =
            prepare_embedded_view(f, child, c, r, vault, shown, lh, width, EmbedWhole(), anchor)
    in
        if height < 0 then
            peek_laid_drawable(laid, width, lh, most)
        else let
            val () = peek_laid_record(
                child,
                anchor,
                laid,
                width,
                lh,
                most,
                peek_content_h(child, height),
                c
            )
        in
            true
        end
    end

(* The highest the text may be inside the box: look.lines rows, at most the window's room (0
   when the window has none). *)
fun peek_most(at: PeekPlace, look: PeekLook): [v:nat | v <= PX_MAX - 2 * PEEK_PAD] int(v) = let
    val (pf | rows) = arith_mul_bounded{PEEK_LINES_MAX,PX_MAX}(look.lines, at.lh)
    prval () = arith_mul_nat_bound{PEEK_LINES_MAX,PX_MAX}(pf)
    val avail = at.h - 2 * (PEEK_MARGIN + PEEK_PAD)
    val room = (if avail >= 0 then avail else 0): [v:nat | v <= PX_MAX - 2 * PEEK_PAD] int(v)
in
    if rows <= room then rows else room
end

(* The text's height inside the box: the note's, at most peek_most. *)
fun peek_inner_h{ht:nat}(
    height: int(ht),
    at: PeekPlace,
    look: PeekLook
): [v:nat | v <= ht; v <= PX_MAX - 2 * PEEK_PAD] int(v) = let
    val most = peek_most(at, look)
in
    if height <= most then height else most
end

(* The laid out note in its box: as high as its text (no room is left below a short note), at
   most the rows chosen and the window's room; its text scrolled up by the held scroll, which the
   drawing keeps inside the text's range. *)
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
    (* the selection made in the box, under the text as the editor draws it *)
    val () =
        if peek_doc_selected(child) then
            visual_draw_selection(f, r, child, embed_text_x(f, bx), top, scroll, at.lh, scratch)
        else
            ()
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

(* ---- The image ------------------------------------------------------------------- *)

(* x below 64 y: its quotient by y is below 64 (q y <= x < 64 y). *)
prfn below64{x,y:int | x >= 0; y > 0; x < 64 * y}(): [0 <= ndiv(x,y); ndiv(x,y) < 64] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval pe = mul_add_const{~64}(pq)
in
    sif q >= 64 then mul_nat_nat_nat(pe) else ()
end

(* k 64ths of text, rounded down: at most text (text k <= 64 text). *)
fun peek_64ths{t:nat | t <= PX_MAX}{k:nat | k < 64}(
    text: int(t),
    k: int(k)
): [v:nat | v <= t] int(v) = let
    val [c:int] (pf | scaled) = arith_mul_bounded{64,PX_MAX}(k, text)
    prval () = mul_nat_nat_nat(pf)
    prval () = mul_nat_nat_nat(mul_negate(mul_add_const{~64}(pf)))
    prval [q:int,r:int] pdm = divmod_istot{c,64}()
    prval () = divmod_mul_elim(pdm)
in
    arith_ndiv(scaled, 64)
end

(* The box width at which an image now height high (above most) comes to most: the text width
   (box less pad) scaled by most / height in 64ths, rounded down. *)
fun peek_narrower{bw:nat | bw <= PX_MAX}{p:nat}{m:nat | m <= PX_MAX}{ht:int | ht > m}(
    box: int(bw),
    pad: int(p),
    most: int(m),
    height: int(ht)
): [v:nat | v <= bw] int(v) =
    if box <= pad then
        box
    else let
        prval () = below64{64 * m,ht}()
        val k = arith_ndiv(64 * most, height)
    in
        pad + peek_64ths(box - pad, k)
    end

(* The fit starts again at the text column when the column or the highest inner height moved
   (the window, the choices). *)
fun peek_fit_aim(fit: &PeekFit >> _, column: PxNat, most: PxNat): void =
    if ieq(fit.column, column) andalso ieq(fit.most, most) then
        ()
    else
        fit := @{column = column, most = most, box = column}

(* The image at the box width box, now height high, above most: the next frame lays it out
   narrower, so that it comes to the box's height keeping its aspect. *)
fun peek_fit_narrow{m,ht:nat | m <= PX_MAX; ht > m}(
    fit: &PeekFit >> _,
    lh: PxNat,
    most: int(m),
    height: int(ht),
    c: !Cache
): void = let
    val narrow = peek_narrower(fit.box, lh + EMBED_RIGHT_PADDING_PIXELS, most, height)
in
    if narrow < fit.box then let
        val () = fit.box := narrow
    in
        cache_work_mark_pending(c)
    end else
        ()
end

(* Once the image's layout has settled, one higher than the box may be is narrowed. *)
fun peek_fit_step(fit: &PeekFit >> _, laid: &PeekLaid, lh: PxNat, c: !Cache): void = let
    val most = fit.most
    val height = laid.height
in
    case+ laid.laid of
    | PeekUnlaid() => ()
    | PeekSettling() => ()
    | PeekSettled() =>
        if height > most then
            peek_fit_narrow(fit, lh, most, height, c)
        else
            ()
end

(* The image the link names: laid out at the fit's box width (the column, narrower while it is
   higher than the box may be) and drawn in its box as a note is. *)
fun peek_image_box{nD1,tD1:nat}{rm:nat | rm <= PX_MAX}(
    f: !Font,
    r: !Rend,
    image: !DocOf(nD1, tD1),
    shown: !Buf,
    anchor: !Buf,
    laid: &PeekLaid >> _,
    fit: &PeekFit >> _,
    at: PeekPlace,
    look: PeekLook,
    room: int(rm),
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): PeekFrame = let
    val most = peek_most(at, look)
    val () = peek_fit_aim(fit, peek_width(f, r, look.columns, at.lh, room), most)
    val bw = fit.box
    val width = embed_text_width(f, r, bw)
    val ready = peek_lay_out(f, r, image, shown, anchor, laid, width, at.lh, most, vault, c)
in
    if ready then let
        val frame = peek_held_box(f, r, image, anchor, laid, at, look, bw, vault, c, scratch)
        val () = peek_fit_step(fit, laid, at.lh, c)
    in
        frame
    end else
        peek_nothing()
end

(* The held note's images fitted to the box: at most most high (none when the window leaves the
   box no room). *)
fun peek_image_fit{nD1,tD1:nat}{m:nat | m <= PX_MAX}(
    child: !DocOf(nD1, tD1),
    most: int(m)
): ImageFit =
    if most > 0 then
        @{to = ImageFitToBox(), doc = doc_identity(child), most = most, tallest = 0}
    else
        image_fit_column()

(* The highest image of the held note seen in its layouts so far (the pass's, when this pass laid
   it out). *)
fun peek_tallest_seen(tallest: int, fit: ImageFit): int =
    if igt(fit.tallest, tallest) then
        fit.tallest
    else
        tallest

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
            val most = peek_most(at, look)
            (* the note's own images are laid out and drawn at most as high as the box may be *)
            val previous = work_image_fit(c)
            val () = work_set_image_fit(c, peek_image_fit(child, most))
            val ready = peek_lay_out(f, r, child, shown, anchor, laid, width, at.lh, most, vault, c)
            val () = laid.tallest := peek_tallest_seen(laid.tallest, work_image_fit(c))
            val frame =
                if ready then
                    peek_held_box(f, r, child, anchor, laid, at, look, bw, vault, c, scratch)
                else
                    peek_nothing()
            val () = work_set_image_fit(c, previous)
            prval () = fold@(note)
        in
            frame
        end
    | @PeekNoteImage(image, shown, laid, fit) => let
            val frame = peek_image_box(
                f,
                r,
                image,
                shown,
                anchor,
                laid,
                fit,
                at,
                look,
                room,
                vault,
                c,
                scratch
            )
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
