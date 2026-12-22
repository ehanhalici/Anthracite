(* ---- The link drawn under a point ---------------------------------------------------

   A link is found where it is drawn, not where a caret put at the point would go. The caret
   goes to the nearest boundary between glyphs, and at a boundary the source offset is the last
   one drawn there: past the hidden markup after a glyph, so a press on the right half of a
   one-letter link (`ar[d](x)u`, `[**q**](x)`) gives the offset after the whole link, or one
   inside the hidden opening of the link beside it (`[q](x)[k](y)`). So the links the point may
   be on are the one holding that offset and the last one ending at or before it; the point is
   on one when its x lies in the span the link is drawn in on the point's row. The hover
   preview, a press (point_hit.hats) and a click inside an embed all ask here. *)

(* A link node (a wiki or a markdown link) under a point, its span on the point's row (left,
   right) and that row's top; node = ~1 when the point is on no link. *)
typedef LinkUnder(n:int) = [k:int | ~1 <= k; k < n] @{
    node = int(k),
    left = CaretX,
    right = CaretX,
    top = WindowY
}

fn link_under_none{n:nat}():<> LinkUnder(n) = @{node = ~1, left = 0, right = 0, top = 0}

fn is_link_kind(k: NodeKind):<1> bool = is_kind(k, KWiki) orelse is_kind(k, KLink)

(* The first link or embed node from k whose span holds offset; n when none does. Each step
   visits one of the n nodes. *)
fun link_held_run{n,t:nat | n <= DOC_NODE_MAX}{k:nat | k <= n} .<n-k>. (
    d: !DocOf(n, t),
    n: int(n),
    offset: DocPos,
    k: int(k)
):<1> [r:nat | r <= n] int(r) =
    if k >= n then
        n
    else if ile(doc_node_start_at(d, k), offset)
        andalso ilt(offset, doc_node_end_at(d, k))
        andalso (is_link_kind(doc_node_kind_at(d, k))
            orelse is_kind(doc_node_kind_at(d, k), KEmbed))
    then
        k
    else
        link_held_run(d, n, offset, k + 1)

(* The link node from k on that ends last at or before offset (best: the one so far, ~1 for
   none). Each step visits one of the n nodes. *)
fun link_before_run{n,t:nat | n <= DOC_NODE_MAX}{k:nat | k <= n}{b:int | ~1 <= b; b < n} .<n-k>. (
    d: !DocOf(n, t),
    n: int(n),
    offset: DocPos,
    k: int(k),
    best: int(b)
):<1> [r:int | ~1 <= r; r < n] int(r) =
    if k >= n then
        best
    else let
        val fits = ile(doc_node_end_at(d, k), offset) andalso is_link_kind(doc_node_kind_at(d, k))
        val later =
            if best < 0 then
                true
            else
                ilt(doc_node_end_at(d, best), doc_node_end_at(d, k))
    in
        if fits andalso later then
            link_before_run(d, n, offset, k + 1, k)
        else
            link_before_run(d, n, offset, k + 1, best)
    end

(* Node k (a link, a task's box) as drawn on the row whose top is top: from its start (or the
   row's left) to its end (or past the row's right); x must lie there. *)
fn span_drawn_at{n,t:nat}{k:nat | k < n}(
    f: !Font,
    d: !DocOf(n, t),
    k: int(k),
    x: CaretX,
    top: WindowY,
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> LinkUnder(n) = let
    val first = visual_offset_point(f, d, doc_node_start_at(d, k), colx, oy, scroll, scratch)
    val last = visual_offset_point(f, d, doc_node_end_at(d, k), colx, oy, scroll, scratch)
    val @(from, to) = @(first.x, last.x)
    val starts = ieq(first.y, top)
    val ends = ieq(last.y, top)
    val on_row = ile(first.y, top) andalso ile(top, last.y)
    (* a link on one row of right-to-left text starts at its right *)
    val left =
        if starts andalso ends then
            min(from, to)
        else if starts then
            from
        else
            0
    val right =
        if starts andalso ends then
            max(from, to)
        else if ends then
            to
        else
            PX_MAX_VALUE
in
    if on_row andalso ige(x, left) andalso ilt(x, right) then
        @{node = k, left = left, right = right, top = top}
    else
        link_under_none{n}()
end

(* The last link ending at or before offset, when the point is on it. *)
fn link_under_before{n,t:nat}(
    f: !Font,
    d: !DocOf(n, t),
    offset: DocPos,
    x: CaretX,
    top: WindowY,
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    scratch: &Buf >> _
):<1> LinkUnder(n) = let
    val k = link_before_run(d, doc_node_count(d), offset, 0, ~1)
in
    if k >= 0 then
        span_drawn_at(f, d, k, x, top, colx, oy, scroll, scratch)
    else
        link_under_none{n}()
end

(* The link of d drawn under (x, y), d drawn with its text column at colx from oy, scrolled by
   scroll. A point on an embed is on no link here (its box is searched on its own). *)
fn link_under{n,t:nat}(
    f: !Font,
    d: !DocOf(n, t),
    x: CaretX,
    y: PointY,
    colx: ColX,
    oy: WindowY,
    scroll: DocYD,
    lh: PxSumNat,
    scratch: &Buf >> _
):<1> LinkUnder(n) = let
    val offset = visual_click_source(f, d, x, y, colx, oy, scroll, scratch)
    val held = link_held_run(d, doc_node_count(d), offset, 0)
    val top = (visual_offset_point(f, d, offset, colx, oy, scroll, scratch)).y
in
    if held < doc_node_count(d) then
        if is_kind(doc_node_kind_at(d, held), KEmbed) then
            link_under_none{n}()
        else let
            val on = span_drawn_at(f, d, held, x, top, colx, oy, scroll, scratch)
        in
            if on.node >= 0 then
                on
            else
                link_under_before(f, d, offset, x, top, colx, oy, scroll, scratch)
        end
    else
        link_under_before(f, d, offset, x, top, colx, oy, scroll, scratch)
end
