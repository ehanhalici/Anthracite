(* Over 2^28 words the bottom index is not built; doc_visual_node_bottom then reports found=false. *)
fun visual_index_capacity(rows: VisualRows): VisualRows = rows

(* Node i of nn lands at word b + i; the table was grown to 4(b+nn) bytes first, so each store is proven. *)
fun visual_prefix{n,t:nat}{c,b,i:nat | 4 * (b + n) <= c; i <= n} .<n-i>. (
    d: !DocOf(n, t),
    data: !BufN(c),
    nn: int(n),
    base: int(b),
    i: int(i),
    previous: int
): void =
    if i < nn then let
        val bottom = imax(previous, iadd(doc_node_y_at(d, i), doc_node_height_at(d, i)))
        val () = bufn_set32(data, base + i, bottom)
    in
        visual_prefix(d, data, nn, base, i + 1, bottom)
    end else
        ()

fun visual_prefix_open{nD1,tD1:nat}(d: !DocOf(nD1, tD1), data: &Buf >> Buf, rows: int): void = let
    val nn = doc_node_count(d)
    val [r:int] r = airlock_int(rows)
in
    if r >= 0 then let
        val b = r * VISUAL_ROW_WORDS
        val () = buf_index_var(data)
        val () = bufn_reserve(data, 4 * (b + nn))
        val () = visual_prefix(d, data, nn, b, 0, 0)
        val () = bufn_set_len(data, 4 * (b + nn))
    in
        buf_unindex_var(data)
    end else
        println!("event=visual_index status=rejected reason=negative_rows rows=", rows)
end

fun visual_index{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: VisualRows): VisualRows = let
    val+ VisualRows(t, m, l, data, n, k, plans) = rows
    val words = iadd(imul(n, VISUAL_ROW_WORDS), doc_nnodes(d))
in
    if igt(words, 268435455) then
        visual_index_capacity(rows)
    else let
        val+ ~VisualRows(t, m, l, old, n, k, plans) = rows
        var data: Buf = old
        val () = visual_prefix_open(d, data, n)
    in
        VisualRows(t, m, l, data, n, k, plans)
    end
end

fun visual_reindex{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    state: Option_vt(VisualRows)
): Option_vt(VisualRows) =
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

fun bottom_at{c:nat}(data: !BufN(c), at: int): @{found = bool, value = int} = let
    val len = bufn_len(data)
    val [a:int] a = airlock_int(at)
in
    if a >= 0 then (
        if 4 * a + 4 <= len then
            @{found = true, value = bufn_get32(data, a)}
        else
            @{found = false, value = 0}
    ) else
        @{found = false, value = 0}
end

fun visual_bottom{b:bool}(
    state: !option_vt(VisualRows, b),
    index: int
): @{found = bool, value = int} =
    case+ state of
    | None_vt() => @{found = false, value = 0}
    | Some_vt(rows) => let
            val+ @VisualRows(t, m, l, data, n, k, plans) = rows
            val at = iadd(imul(n, VISUAL_ROW_WORDS), index)
            val () = buf_index_var(data)
            val r = bottom_at(data, at)
            val () = buf_unindex_var(data)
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
