(* A buffer of at least want bytes that begins with the bytes of the layout table. *)
fun layout_grown{k:pos}(lay: &Buf >> Buf, want: int(k)):<1> Buf = let
    var fresh = buf_make(want)
    val () = buf_index_var(lay)
    val () = buf_index_var(fresh)
    val used = bufn_capacity(lay)
    val () = bufn_reserve(fresh, used)
    val () = bufn_copy(fresh, 0, lay, 0, used)
    val () = buf_unindex_var(fresh)
    val () = buf_unindex_var(lay)
in
    fresh
end

fun ensure_layout_capacity{nD1,tD1:nat}{k:nat}(d: !DocOf(nD1, tD1), need: int(k)):<1> void =
    case+ d of
    | @DOC(s) => let
            val cap = buf_cap(s.lay)
        in
            if cap >= need then
                fold@(d)
            else let
                val want = max(need, arith_mul(cap, 2))
                val fresh = layout_grown(s.lay, want)
                val old = s.lay
                val () = s.lay := fresh
                val () = fold@(d)
            in
                buf_free(old)
            end
        end

implement doc_line_start(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = lines_start(s.lines, i)
        in
            fold@(d);
            v
        end

implement doc_layout_store_line_px(d, line, y, step) = let
    val () = ensure_layout_capacity(d, layout_line_need(line))
in
    case+ d of
    | @DOC(s) => let
            val () = layout_line_store(s.lay, line, y, step)
        in
            fold@(d)
        end
end

implement doc_line_top(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = (
                if i < lines_count(s.lines) then
                    layout_line_top(s.lay, i)
                else
                    0LL
            ): DocPx
        in
            fold@(d);
            v
        end

implement doc_line_extent(d, i) =
    case+ d of
    | @DOC(s) => let
            val v = (
                if i < lines_count(s.lines) then
                    layout_line_extent(s.lay, i)
                else
                    0LL
            ): DocPx
        in
            fold@(d);
            v
        end

fun rebuild_lines{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void =
    case+ d of
    | @DOC(s) => let
            val () = lines_of_text(s.lines, s.gap)
        in
            fold@(d)
        end

implement doc_line_of(d, off) =
    case+ d of
    | @DOC(s) => let
            val line = lines_holding(s.lines, off)
        in
            fold@(d);
            line
        end

fn lines_from{n,c:nat | n <= DOC_LINE_MAX}(
    lines: !LineTableOf(n, c),
    line: DocLine,
    off: Sz
):<!ntm> DocLine = let
    val n = lines_count(lines)
in
    if n <= 1 then
        0
    else if off = 0 then
        0
    else if line >= n then
        lines_holding(lines, off)
    else if lines_start(lines, line) > off then
        lines_holding(lines, off)
    else
        lines_walk_to(lines, n, line, off)
end

implement doc_line_from(d, line, off) =
    case+ d of
    | @DOC(s) => let
            val at = lines_from(s.lines, line, off)
        in
            fold@(d);
            at
        end
