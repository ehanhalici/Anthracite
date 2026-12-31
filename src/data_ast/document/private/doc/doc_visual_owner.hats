fun visual_release(slot: Option_vt(VisualRows)):<1> void =
    case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(rows) => visual_rows_dispose(rows)

implement doc_identity(d) =
    case+ d of
    | @DOC(s) => let
            val identity = gap_ptr(s.gap)
            prval () = fold@(d)
        in
            identity
        end

implement doc_request_jump(d, line) =
    case+ d of
    | @DOC(s) => let
            val () = s.pending_jump := line
        in
            fold@(d)
        end

implement doc_take_jump(d) =
    case+ d of
    | @DOC(s) => let
            val line = s.pending_jump
            val () = s.pending_jump := ~1
            prval () = fold@(d)
        in
            line
        end

implement doc_request_place(d, line) =
    case+ d of
    | @DOC(s) => let
            val () = s.pending_place := line
        in
            fold@(d)
        end

fn place_asked{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [l:int | ~1 <= l; l < DOC_LINE_MAX] int(l) =
    case+ d of
    | @DOC(s) => let
            val line = s.pending_place
            prval () = fold@(d)
        in
            line
        end

implement doc_take_place(d) = let
    val line = place_asked(d)
    val () = (
        case+ d of
        | @DOC(s) => let
                val () = s.pending_place := ~1
            in
                fold@(d)
            end
    )
in
    line
end

(* The last line whose top is not below y, from lo up to below hi. *)
fun place_search{nD1,tD1:nat}{lo,hi:nat | lo < hi; hi <= DOC_LINE_MAX} .<hi-lo>. (
    d: !DocOf(nD1, tD1),
    y: DocY,
    lo: int(lo),
    hi: int(hi)
):<1> [l:nat | l < DOC_LINE_MAX] int(l) =
    if hi - lo <= 1 then
        lo
    else let
        val mid = lo + half(hi - lo)
    in
        if doc_line_top(d, mid) <= y then
            place_search(d, y, mid, hi)
        else
            place_search(d, y, lo, mid)
    end

implement doc_place_of(d, y) = let
    val asked = place_asked(d)
    val n = doc_nlines(d)
in
    if asked >= 0 then
        @{line = asked, within = y}
    else if n <= 0 then
        @{line = 0, within = y}
    else if doc_layout_cache_extent(d) <= 0LL then
        @{line = 0, within = y}
    else let
        val line = place_search(d, y, 0, n)
        val top = doc_line_top(d, line)
    in
        if top <= y then
            @{line = line, within = y - top}
        else
            @{line = 0, within = y}
    end
end

fun follow_set{nD1,tD1:nat}(d: !DocOf(nD1, tD1), pending: bool):<!ntm,!wrt> void =
    case+ d of
    | @DOC(s) => let
            val () = s.follow_caret := pending
        in
            fold@(d)
        end

implement doc_request_follow(d) = follow_set(d, true)

implement doc_drop_follow(d) = follow_set(d, false)

implement doc_take_follow(d) =
    case+ d of
    | @DOC(s) => let
            val pending = s.follow_caret
            val () = s.follow_caret := false
            prval () = fold@(d)
        in
            pending
        end

implement doc_visual_take(d) =
    case+ d of
    | @DOC(s) => let
            val rows = s.visual
            val () = s.visual := None_vt()
            prval () = fold@(d)
        in
            rows
        end

implement doc_visual_put(d, rows) =
    case+ d of
    | @DOC(s) => let
            val old = s.visual
            val () = s.visual := rows
            val () = visual_release(old)
            prval () = fold@(d)
        in
            ()
        end

implement doc_anchor_index_take(d) =
    case+ d of
    | @DOC(s) => let
            val index = s.anchors
            val () = s.anchors := AnchorsUnbuilt()
            prval () = fold@(d)
        in
            index
        end

implement doc_anchor_index_put(d, index) =
    case+ d of
    | @DOC(s) => let
            val old = s.anchors
            val () = s.anchors := index
            val () = anchor_index_free(old)
            prval () = fold@(d)
        in
            ()
        end

fun visual_current{b:bool}(slot: !option_vt(VisualRows, b), version: DocCounter):<1> bool =
    case+ slot of
    | None_vt() => false
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, k, plans) = rows
        in
            k.version = version
        end

implement doc_visual_active(d) =
    case+ d of
    | @DOC(s) => let
            val active = visual_current(s.visual, s.ver)
            prval () = fold@(d)
        in
            active
        end

fn visual_width{b:bool}(slot: !option_vt(VisualRows, b)):<> PxNat =
    case+ slot of
    | None_vt() => 0
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, key, plans) = rows
        in
            key.width
        end

implement doc_visual_width(d) =
    case+ d of
    | @DOC(s) => let
            val width = visual_width(s.visual)
            prval () = fold@(d)
        in
            width
        end

fn visual_projection{b:bool}(slot: !option_vt(VisualRows, b)):<> VisualProjection =
    case+ slot of
    | None_vt() => VisualSource()
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, key, plans) = rows
        in
            key.projection
        end

implement doc_visual_projection(d) =
    case+ d of
    | @DOC(s) => let
            val projection = visual_projection(s.visual)
            prval () = fold@(d)
        in
            projection
        end

(* The rows between the two line words of the line; 0 when they are not known. *)
fun visual_count{b:bool}(
    slot: !option_vt(VisualRows, b),
    version: DocCounter,
    line: DocLineCount
):<1> RowGap =
    case+ slot of
    | None_vt() => 0
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, k, plans) = rows
        in
            if k.version = version then (
                case+ visual_rows_line_pending(rows, line) of
                | LineSettled() => let
                        (* not found reads as no rows *)
                        val @{found = _, at = count} = visual_rows_count(rows, line)
                    in
                        count
                    end
                | LinePending() => 0
                | LineOutsideTable() =>
                    0 (* no rows known for a line outside the table: the same "no count" as a pending line *)
            ) else
                0
        end

fun visual_line_gap{n,t:nat}(d: !DocOf(n, t), line: DocLineCount):<1> RowGap =
    case+ d of
    | @DOC(s) => let
            val count = visual_count(s.visual, s.ver, line)
            prval () = fold@(d)
        in
            count
        end

(* The line words rise with the lines; a pair that falls is reported and counts no row. *)
implement doc_visual_line_rows(d, line) = let
    val count = visual_line_gap(d, line)
in
    if count >= 0 then
        count
    else let
        val () = stored_rejected(d, "negative", "visual_row_count", count)
    in
        0
    end
end

implement doc_visual_line_rows_upto(d, line, most) = let
    val count = doc_visual_line_rows(d, line)
in
    if count <= most then
        count
    else let
        val () = stored_rejected(d, "beyond_line_bytes", "visual_row_count", count)
    in
        0
    end
end

fn media_state{n:nat}(index: !MediaIndex(n)):<> MediaState =
    case+ index of
    | MediaStale() => MediaUnbuilt()
    | MediaNone() => MediaReady()
    | MediaBuilt(_, _) => MediaReady()

implement doc_media_state(d) =
    case+ d of
    | @DOC(s) => let
            val state = media_state(s.media)
            prval () = fold@(d)
        in
            state
        end

fn media_count{n:nat}(index: !MediaIndex(n)):<> [k:nat] int(k) =
    case+ index of
    | MediaStale() => 0
    | MediaNone() => 0
    | MediaBuilt(_, k) => k

implement doc_media_count(d) =
    case+ d of
    | @DOC(s) => let
            val k = media_count(s.media)
            prval () = fold@(d)
        in
            k
        end

fn media_node{n:nat}(index: !MediaIndex(n), i: Nat):<!ntm> NodeIxRead(n) =
    case+ index of
    | MediaStale() => @{found = false, at = 0}
    | MediaNone() => @{found = false, at = 0}
    | MediaBuilt(nodes, k) =>
        if i < k then let
            val [r:int] r = arrayptr_get_at_gint<NodeIx(n)>(nodes, i)
        in
            @{found = true, at = r}
        end else
            @{found = false, at = 0}

implement doc_media_node(d, i) =
    case+ d of
    | @DOC(s) => let
            val node = media_node(s.media, i)
            prval () = fold@(d)
        in
            node
        end

fn is_media_kind(k: NodeKind):<1> bool =
    is_kind(k, KImage) orelse is_kind(k, KEmbed) orelse is_kind(k, KMathb)

(* The media nodes from i on, added to the count k, and the last of them. *)
fun media_tally
    {n,t:nat | n <= DOC_NODE_MAX}
    {i,k:nat | k <= i; i <= n}
    {r:int | ~1 <= r; r < n; k == 0 || r >= 0}
    .<n-i>.
(
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    k: int(k),
    last: int(r)
):<1> [k2:nat | k2 <= n][r2:int | ~1 <= r2; r2 < n; k2 == 0 || r2 >= 0] @(int(k2), int(r2)) =
    if i >= n then
        @(k, last)
    else if is_media_kind(doc_node_kind_at(d, i)) then
        media_tally(d, n, i + 1, k + 1, i)
    else
        media_tally(d, n, i + 1, k, last)

(* The places from j on take the media nodes from i on; the walk ends with the last place. *)
fun media_fill
    {n,t:nat | n <= DOC_NODE_MAX}
    {l:addr}
    {k:nat | k <= DOC_NODE_MAX}
    {i,j:nat | i <= n; j <= k}
    .<n-i>.
(
    d: !DocOf(n, t),
    n: int(n),
    nodes: !arrayptr(NodeIx(n), l, k),
    k: int(k),
    i: int(i),
    j: int(j)
):<1> void =
    if j >= k then
        ()
    else if i >= n then
        ()
    else if is_media_kind(doc_node_kind_at(d, i)) then let
        val () = arrayptr_set_at_gint<NodeIx(n)>(nodes, j, i)
    in
        media_fill(d, n, nodes, k, i + 1, j + 1)
    end else
        media_fill(d, n, nodes, k, i + 1, j)

fn media_index_make{n,t:nat}(d: !DocOf(n, t)):<1> MediaIndex(n) = let
    prval () = doc_bounds(d)
    val n = doc_node_count(d)
    val @(k, last) = media_tally(d, n, 0, 0, ~1)
in
    if k = 0 then
        MediaNone()
    else let
        val nodes = mem_array_make_elt<NodeIx(n)>(i2sz(k), last)
        val () = media_fill(d, n, nodes, k, 0, 0)
    in
        MediaBuilt(nodes, k)
    end
end

implement doc_media_build(d) = let
    val index = media_index_make(d)
in
    case+ d of
    | @DOC(s) => let
            val old = s.media
            val () = s.media := index
            val () = media_index_free(old)
            prval () = fold@(d)
        in
            ()
        end
end
