(* Over 2^28 words the bottom index is not built; doc_visual_node_bottom then reports found=false. *)
macdef VISUAL_BOTTOM_MAX = 2147483647

(* A size a table of the document does not hold, rejected visibly: event names the table, key=value
   the rejected size. *)
fun table_rejected(event: string, reason: string, key: string, value: int):<1> void =
    println!("event=", event, " status=rejected reason=", reason, " ", key, "=", value)

fun visual_index_rejected(reason: string, key: string, value: int):<1> void =
    table_rejected("visual_index", reason, key, value)

fn visual_index_capacity(rows: VisualRows):<> VisualRows = rows

(* Node i of nn lands at word b + i; the table was grown to 4(b+nn) bytes first, so each store is
   proven. A bottom is a document coordinate and a word holds an int: from the first node whose
   bottom passes 2^31 - 1 on (the bottoms only grow) no node is indexed, visibly, and
   doc_visual_node_bottom reports found=false for them. Returns the count of indexed nodes. *)
fun visual_prefix{n,t:nat}{c,b,i:nat | 4 * (b + n) <= c; i <= n} .<n-i>. (
    d: !DocOf(n, t),
    data: !BufN(c),
    nn: int(n),
    base: int(b),
    i: int(i),
    previous: int
):<1> [j:nat | j <= n] int(j) =
    if i < nn then let
        val reach = doc_node_top_at(d, i) + doc_node_extent_at(d, i)
    in
        if reach <= llint_of_int(VISUAL_BOTTOM_MAX) then let
            val bottom = max(previous, int_of_llint(reach))
            val () = bufn_set32(data, base + i, bottom)
        in
            visual_prefix(d, data, nn, base, i + 1, bottom)
        end else let
            val () = visual_index_rejected("beyond_int", "node", i)
        in
            i
        end
    end else
        i

fun visual_prefix_open{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    data: &Buf >> Buf,
    rows: int
):<1> void = let
    val nn = doc_node_count(d)
    val [r:int] r = airlock_int(rows)
in
    if r >= 0 then let
        val b = r * VISUAL_ROW_WORDS
        val () = buf_index_var(data)
        val () = bufn_reserve(data, 4 * (b + nn))
        val j = visual_prefix(d, data, nn, b, 0, 0)
        val () = bufn_set_len(data, 4 * (b + j))
    in
        buf_unindex_var(data)
    end else
        visual_index_rejected("negative_rows", "rows", rows)
end

fun visual_index{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: VisualRows):<1> VisualRows = let
    val+ VisualRows(t, m, l, data, n, k, plans) = rows
    val words = arith_add(arith_mul(n, VISUAL_ROW_WORDS), doc_nnodes(d))
in
    if igt(words, 268435455) then
        visual_index_capacity(rows)
    else let
        val+ ~VisualRows(t, m, l, old, n, k, plans) = rows
        var data: Buf = buf_index_close(old)
        val () = visual_prefix_open(d, data, n)
        var held = buf_index_open(data)
        (* the index words only grow the table: it still holds the 40 * n bytes of its n rows *)
        val () = bufn_reserve(held, arith_mul(n, 40))
    in
        VisualRows(t, m, l, held, n, k, plans)
    end
end

fun visual_reindex{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    state: Option_vt(VisualRows)
):<1> Option_vt(VisualRows) =
    case+ state of
    | ~None_vt() => None_vt()
    | ~Some_vt(rows) => Some_vt(visual_index(d, rows))

implement doc_visual_index(d) = let
    val state = doc_visual_take(d)
    val () = performance_note(PERF_VISUAL_INDEX_BUILDS, 1)
    val updated = visual_reindex(d, state)
in
    doc_visual_put(d, updated)
end

(* The index words of the rows start at word base: the word of node index is base + index, a word
   of the table when 4 * (base + index) + 4 <= len; a node index past 2^28 words is no word. *)
fn bottom_at{c:nat}(data: !BufN(c), base: int, index: int):<> @{found = bool, value = int} = let
    val len = bufn_len(data)
    val word = (
        case+ text_ix(268435456, index) of
        | @{found = false, at = _} => ~1
        | @{found = true, at = i} =>
            case+ text_ix(268435456, base) of
            | @{found = false, at = _} => ~1
            | @{found = true, at = bs} => arith_add(bs, i)
    ): [w:int | ~1 <= w; w <= 536870911] int(w)
in
    if word >= 0 then
        if 4 * word + 4 <= len then
            @{found = true, value = bufn_get32(data, word)}
        else
            @{found = false, value = 0}
    else
        @{found = false, value = 0}
end

fn visual_bottom{b:bool}(
    state: !option_vt(VisualRows, b),
    index: int
):<> @{found = bool, value = int} =
    case+ state of
    | None_vt() => @{found = false, value = 0}
    | Some_vt(rows) => let
            val+ @VisualRows(t, m, l, data, n, k, plans) = rows
            val base = arith_mul(n, VISUAL_ROW_WORDS)
            val r = bottom_at(data, base, index)
            prval () = fold@(rows)
        in
            r
        end

implement doc_visual_node_bottom(d, index) =
    case+ d of
    | @DOC(s) => let
            val bottom = visual_bottom(s.visual, index)
            prval () = fold@(d)
        in
            bottom
        end
