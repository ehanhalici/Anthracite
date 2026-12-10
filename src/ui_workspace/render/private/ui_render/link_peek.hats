(* ---- The note a link names, under the pointer (application link_peek.hats) ----------

   Reading mode shows the note a wiki link or a markdown link names in a box below the link
   when the pointer rests on it. Finding the link reads the document's rows only (no caret
   moves); drawing the note takes it the way an embed does: the link is resolved and the note
   read through the frame's memo (the shell answers), the document is kept in the cache. *)
#define PEEK_WIDTH 480
#define PEEK_HEIGHT 320
#define PEEK_MISSING_WIDTH 260
#define PEEK_NARROWEST 120
#define PEEK_MARGIN 8
#define PEEK_PAD 8

fun link_spot_none(): LinkSpot = @{kind = LinkSpotNone, node = 0, left = 0, right = 0, top = 0}

(* A node a link may be: a wiki link, a markdown link, or an embed (a box, never a link). *)
fun peek_link_kind(k: NodeKind): bool =
    is_kind(k, KWiki) orelse is_kind(k, KLink) orelse is_kind(k, KEmbed)

(* The first link node from k whose span holds offset; n when none does. Each step visits one
   of the n nodes. *)
fun peek_node_run{n,t:nat | n <= DOC_NODE_MAX}{k:nat | k <= n} .<n-k>. (
    d: !DocOf(n, t),
    n: int(n),
    offset: int,
    k: int(k)
): [r:nat | r <= n] int(r) =
    if k >= n then
        n
    else if ile(doc_node_start_at(d, k), offset)
        andalso ilt(offset, doc_node_end_at(d, k))
        andalso peek_link_kind(doc_node_kind_at(d, k))
    then
        k
    else
        peek_node_run(d, n, offset, k + 1)

(* The span of link node k on the row of offset: from its start (or the row's left) to its
   end (or past the row's right); the pointer x must lie in it. *)
fun link_spot_row{n,t:nat}{k:nat | k < n}(
    f: !Font,
    d: !DocOf(n, t),
    k: int(k),
    offset: int,
    x: int,
    colx: int,
    oy: int,
    scroll: int,
    scratch: &Buf >> _
): LinkSpot = let
    val first = visual_offset_point(f, d, doc_node_start_at(d, k), colx, oy, scroll, scratch)
    val last = visual_offset_point(f, d, doc_node_end_at(d, k), colx, oy, scroll, scratch)
    val here = visual_offset_point(f, d, offset, colx, oy, scroll, scratch)
    val left = if ieq(here.y, first.y) then first.x else 0
    val right =
        if ieq(here.y, last.y) then
            last.x
        else
            PX_MAX_VALUE
in
    if ige(x, left) andalso ilt(x, right) then
        @{kind = LinkSpotNote, node = k, left = left, right = right, top = here.y}
    else
        link_spot_none()
end

(* Link node k names a note: not an embed, not an outside address, not its own note. *)
fun link_spot_node{n,t:nat}{k:nat | k < n}(
    f: !Font,
    d: !DocOf(n, t),
    k: int(k),
    offset: int,
    x: int,
    colx: int,
    oy: int,
    scroll: int,
    scratch: &Buf >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _
): LinkSpot =
    if is_kind(doc_node_kind_at(d, k), KEmbed) then
        link_spot_none()
    else let
        val () = take_path(d, k, rel)
        val () = take_anchor(d, k, anchor)
    in
        if ieq(buf_len(rel), 0) orelse embed_external_path(rel) then
            link_spot_none()
        else
            link_spot_row(f, d, k, offset, x, colx, oy, scroll, scratch)
    end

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
    scratch: &Buf >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _
): LinkSpot = let
    val colx = doc_text_colx(f, r, d, ox, pw)
    val offset = visual_click_source(f, d, x, y, colx, oy, scroll, lh, scratch)
    val n = doc_node_count(d)
    val k = peek_node_run(d, n, offset, 0)
in
    if k < n then
        link_spot_node(f, d, k, offset, x, colx, oy, scroll, scratch, rel, anchor)
    else
        link_spot_none()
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
    scratch: &Buf >> _,
    rel: &Buf >> _,
    anchor: &Buf >> _
): LinkSpot =
    case+ ts of
    | TNil() => link_spot_none()
    | TCons(doc, _, _, scroll, rest) =>
        if idx = 0 then
            link_spot_doc(f, r, doc, x, y, ox, oy, pw, scroll, lh, scratch, rel, anchor)
        else
            link_spot_m(f, r, rest, idx - 1, x, y, ox, oy, pw, lh, scratch, rel, anchor)

implement tabs_link_spot(f, r, ts, idx, x, y, ox, oy, pw, lh, scratch, rel, anchor) = let
    val () = buffer_clear(rel)
    val () = buffer_clear(anchor)
    val i = tab_ix(idx)
in
    if i >= 0 then
        link_spot_m(f, r, ts, i, x, y, ox, oy, pw, lh, scratch, rel, anchor)
    else
        link_spot_none()
end

(* ---- The box ---------------------------------------------------------------------- *)

fun peek_nothing(): PeekFrame = @{drawn = PeekNothing, x = 0, y = 0, w = 0, h = 0}

(* The box's left: a little left of the pointer, kept inside the window. *)
fun peek_left{bw:nat | bw <= PEEK_WIDTH}(x: Px, bw: int(bw), w: PxPos): Px = let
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

fun peek_top_above{bh:nat | bh <= PEEK_HEIGHT}(above: PxSum, bh: int(bh), h: PxPos): Px =
    if above <= h then (
        if above - bh >= PEEK_MARGIN then
            above - bh
        else
            PEEK_MARGIN
    ) else
        PEEK_MARGIN

(* The box's top: below the link, or above it when the window ends first; inside the window. *)
fun peek_top{bh:nat | bh <= PEEK_HEIGHT}(below: PxSum, above: PxSum, bh: int(bh), h: PxPos): Px =
    if below >= PEEK_MARGIN then (
        if below + bh <= h - PEEK_MARGIN then
            below
        else
            peek_top_above(above, bh, h)
    ) else
        peek_top_above(above, bh, h)

(* A link whose note is not there: a small box that says so. *)
fun peek_missing{bw:nat | bw <= PEEK_WIDTH}(
    f: !Font,
    r: !Rend,
    x: Px,
    below: PxSum,
    above: PxSum,
    room: int(bw),
    w: PxPos,
    h: PxPos,
    lh: PxNat
): PeekFrame = let
    val bw = (
        if room <= PEEK_MISSING_WIDTH then
            room
        else
            PEEK_MISSING_WIDTH
    ): [v:nat | v <= PEEK_WIDTH] int(v)
    val text_h = (
        if lh <= PEEK_HEIGHT - 2 * PEEK_PAD then
            lh
        else
            PEEK_HEIGHT - 2 * PEEK_PAD
    ): [v:nat | v <= PEEK_HEIGHT - 2 * PEEK_PAD] int(v)
    val bh = text_h + 2 * PEEK_PAD
    val bx = peek_left(x, bw, w)
    val by = peek_top(below, above, bh, h)
    val () = ui_pane_begin(r, bx, by, bw, bh, col_bg())
    val () = rend_clip_push(r, bx, by, bw, bh)
    val () = draw_s(f, r, bx + 2 * PEEK_PAD, by + PEEK_PAD, "Not bulunamadı", col_muted())
    val () = rend_clip_pop(r)
in
    @{drawn = PeekBox, x = bx, y = by, w = bw, h = bh}
end

(* The loaded note in its box, at most PEEK_HEIGHT tall: as high as its laid out text, the
   part the anchor names at its top. *)
fun peek_note{nD1,tD1:nat}{bw:nat | bw <= PEEK_WIDTH}(
    f: !Font,
    r: !Rend,
    child: !DocOf(nD1, tD1),
    shown: !Buf,
    anchor: !Buf,
    scope: EmbedScope,
    x: Px,
    below: PxSum,
    above: PxSum,
    bw: int(bw),
    w: PxPos,
    h: PxPos,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): PeekFrame = let
    val height = prepare_embedded_view(
        f,
        child,
        c,
        r,
        vault,
        shown,
        lh,
        embed_text_width(f, r, bw),
        scope,
        anchor
    )
in
    (* the layout is work this pass had no share left for: the next pass draws it *)
    if height < 0 then
        peek_nothing()
    else let
        val inner = (
            if height <= PEEK_HEIGHT - 2 * PEEK_PAD then
                height
            else
                PEEK_HEIGHT - 2 * PEEK_PAD
        ): [v:nat | v <= PEEK_HEIGHT - 2 * PEEK_PAD] int(v)
        val bh = inner + 2 * PEEK_PAD
        val bx = peek_left(x, bw, w)
        val by = peek_top(below, above, bh, h)
        val () = ui_pane_begin(r, bx, by, bw, bh, col_bg())
        val top = by + PEEK_PAD
        val () = rend_clip_push(r, bx, top, bw, inner)
        val target = embedded_target(child, scope, anchor)
        val () = draw_embed_contents(
            f,
            r,
            child,
            target,
            bx,
            top,
            bw,
            inner,
            top,
            inner,
            lh,
            vault,
            c,
            scratch
        )
        val () = rend_clip_pop(r)
    in
        @{drawn = PeekBox, x = bx, y = by, w = bw, h = bh}
    end
end

fun peek_scope(anchor: !Buf): EmbedScope =
    if ieq(buf_len(anchor), 0) then
        EmbedWhole()
    else
        EmbedAnchored()

(* The note at shown, whose source is there: taken from the cache or read through the memo. *)
fun peek_source{bw:nat | bw <= PEEK_WIDTH}(
    f: !Font,
    r: !Rend,
    shown: !Buf,
    stamp: EmbedSourceStamp,
    anchor: !Buf,
    x: Px,
    below: PxSum,
    above: PxSum,
    bw: int(bw),
    w: PxPos,
    h: PxPos,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): PeekFrame = let
    val @(child, loaded) = obtain_embed_doc(c, shown, buf_cstr(shown), stamp, 1)
in
    if loaded then let
        val scope = peek_scope(anchor)
        val frame = peek_note(
            f,
            r,
            child,
            shown,
            anchor,
            scope,
            x,
            below,
            above,
            bw,
            w,
            h,
            lh,
            vault,
            c,
            scratch
        )
        val () = save_embed_cache(c, shown, stamp, child, bw, lh)
    in
        frame
    end else let
        val pending = memo_note_pending(c, shown)
        val () = doc_free(child)
    in
        if pending then
            peek_nothing()
        else
            peek_missing(f, r, x, below, above, bw, w, h, lh)
    end
end

(* The resolved path of the link: its source's stamp says whether the note is there. *)
fun peek_resolved{bw:nat | bw <= PEEK_WIDTH}(
    f: !Font,
    r: !Rend,
    full: !Buf,
    anchor: !Buf,
    x: Px,
    below: PxSum,
    above: PxSum,
    bw: int(bw),
    w: PxPos,
    h: PxPos,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): PeekFrame = let
    var shown: Buf = buf_make(buf_len(full))
    val () = with_md(full, shown)
    val @(known, stamp) = memo_stamp_state(c, shown)
    val frame = (
        if not(known) then
            peek_nothing()
        else if not(stamp.exists) then
            peek_missing(f, r, x, below, above, bw, w, h, lh)
        else
            peek_source(
                f,
                r,
                shown,
                stamp,
                anchor,
                x,
                below,
                above,
                bw,
                w,
                h,
                lh,
                vault,
                c,
                scratch
            )
    ): PeekFrame
    val () = buf_free(shown)
in
    frame
end

(* The link resolved through the memo, then its note in a box bw wide. *)
fun peek_link{bw:nat | bw <= PEEK_WIDTH}(
    f: !Font,
    r: !Rend,
    rel: !Buf,
    anchor: !Buf,
    x: Px,
    below: PxSum,
    above: PxSum,
    bw: int(bw),
    w: PxPos,
    h: PxPos,
    lh: PxNat,
    vault: !Buf,
    c: &Cache >> _,
    scratch: &Buf >> _
): PeekFrame = let
    var full: Buf = buf_make(64)
    val known = memo_resolve(c, vault, rel, full)
    (* a link that may not be used resolves to no path: it names no note *)
    val frame = (
        if not(known) then
            peek_nothing()
        else if ieq(buf_len(full), 0) then
            peek_missing(f, r, x, below, above, bw, w, h, lh)
        else
            peek_resolved(f, r, full, anchor, x, below, above, bw, w, h, lh, vault, c, scratch)
    ): PeekFrame
    val () = buf_free(full)
in
    frame
end

implement draw_link_peek(f, r, rel, anchor, x, below, above, w, h, lh, vault, c, scratch) = let
    val room = w - 2 * PEEK_MARGIN
in
    if room < PEEK_NARROWEST then
        peek_nothing()
    else if room <= PEEK_WIDTH then
        peek_link(f, r, rel, anchor, x, below, above, room, w, h, lh, vault, c, scratch)
    else
        peek_link(f, r, rel, anchor, x, below, above, PEEK_WIDTH, w, h, lh, vault, c, scratch)
end
