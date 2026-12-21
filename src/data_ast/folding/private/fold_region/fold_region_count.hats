fn fold_table_clear(regions: &FoldTable >> FoldTableOf(0)):<!wrt> void = let
    val+ ~FoldTableOf(rows, room, _) = regions
in
    regions := FoldTableOf(rows, room, 0)
end

(* Room for one more record: a full table doubles. *)
fun fold_table_room{n:nat | n < FR_RECORDS_MAX}(regions: FoldTableOf(n)):<1> [c:nat |
    n < c;
    c <= FR_RECORDS_MAX
] [l:addr] @(arrayptr(DocRegion, l, c), int(c), int(n)) = let
    val+ ~FoldTableOf{n,c}(rows, room, n) = regions
in
    if n < room then
        @(rows, room, n)
    else let
        val wider = max(INITIAL_REGIONS, min(room + room, FR_RECORDS_MAX_VALUE))
        val grown = mem_array_grow<DocRegion>(rows, i2sz(room), i2sz(wider), region_blank())
    in
        @(grown, wider, n)
    end
end

(* A record past FR_RECORDS_MAX is rejected visibly: the table keeps what it holds. *)
fun fold_region_append(
    regions: &FoldTable >> _,
    rejected: &FoldRejections >> _,
    region: DocRegion
):<1> void =
    if fold_region_count(regions) < FR_RECORDS_MAX_VALUE then let
        val @(rows, room, n) = fold_table_room(regions)
        val () = arrayptr_set_at_gint<DocRegion>(rows, n, region)
    in
        regions := FoldTableOf(rows, room, n + 1)
    end else
        rejected := FoldReasonsMore(FoldTooManyRegions, region.owner, rejected)

(* The first record of [i, n) the line owns, or ~1. *)
fun region_of_line_from{n,i:nat | i <= n; n <= FR_RECORDS_MAX} .<n-i>. (
    regions: !FoldTableOf(n),
    n: int(n),
    i: int(i),
    line: Sz
):<1> [r:int | ~1 <= r; r < n] int(r) =
    if i < n then let
        val row = fold_region_at(regions, i)
    in
        if row.owner = line then
            i
        else
            region_of_line_from(regions, n, i + 1, line)
    end else
        ~1

implement fold_region_of_line(regions, line) = let
    val n = fold_region_count(regions)
in
    region_of_line_from(regions, n, 0, line)
end

(* The line scans below walk the bytes [p, e) with e <= t <= FOLD_TEXT_MAX
   proven; the wrappers take the line bounds as natural numbers: a range that
   is empty or starts at/after the end of the text stops the scan (its
   empty-range result), and an end past the text is the end of the text. *)
fun line_skip_ws{n,t:nat | t <= FOLD_TEXT_MAX}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) =
    if p >= e then
        e
    else let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) then
            line_skip_ws(d, p + 1, e)
        else
            p
    end

(* A column grows by at most 4 per byte, so col <= 4 * p bounds it by the text. *)
fun line_visual_indent_scan
    {n,t:nat | t <= FOLD_TEXT_MAX}
    {p,e:nat | p <= e; e <= t}
    {col:nat | col <= 4 * p}
    .<e-p>.
(d: !DocOf(n, t), p: int(p), e: int(e), col: int(col)):<1> [r:nat] int(r) =
    if p >= e then
        col
    else let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_SPACE) then
            line_visual_indent_scan(d, p + 1, e, col + 1)
        else if ieq(b, CHAR_TAB) then
            line_visual_indent_scan(d, p + 1, e, col + TAB_WIDTH_SPACES)
        else
            col
    end

fun line_visual_indent{n,t:nat | t <= FOLD_TEXT_MAX}{p,e:nat}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [r:nat] int(r) = let
    val t = doc_text_len(d)
in
    if e > t then (
        if p >= t then
            0
        else
            line_visual_indent_scan(d, p, t, 0)
    ) else if p >= e then
        0
    else
        line_visual_indent_scan(d, p, e, 0)
end

fun line_is_empty_scan{n,t:nat | t <= FOLD_TEXT_MAX}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> bool =
    if p >= e then
        true
    else let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB) orelse ieq(b, CHAR_LF) orelse ieq(b, CHAR_CR)
        then
            line_is_empty_scan(d, p + 1, e)
        else
            false
    end

fun line_is_empty{n,t:nat | t <= FOLD_TEXT_MAX}{p,e:nat}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> bool = let
    val t = doc_text_len(d)
in
    if e > t then (
        if p >= t then
            true
        else
            line_is_empty_scan(d, p, t)
    ) else if p >= e then
        true
    else
        line_is_empty_scan(d, p, e)
end

(* A run of more than MAX_HEADING_LEVEL hashes is not a heading whatever
   follows, so the count stops there: hashes stays a rank 0..7. *)
fun line_heading_rank_scan
    {n,t:nat | t <= FOLD_TEXT_MAX}
    {p,e:nat | p <= e; e <= t}
    {h:nat | h <= HEADING_MAX}
    .<e-p>.
(d: !DocOf(n, t), p: int(p), e: int(e), hashes: int(h)):<1> [r:nat | r <= HEADING_MAX] int(r) =
    if p >= e then
        (if hashes > 0 then hashes else 0)
    else let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_HASH) then (
            if hashes < MAX_HEADING_LEVEL then
                line_heading_rank_scan(d, p + 1, e, hashes + 1)
            else
                0
        ) else if hashes > 0
            andalso (ieq(b, CHAR_SPACE)
                orelse ieq(b, CHAR_TAB)
                orelse ieq(b, CHAR_LF)
                orelse ieq(b, CHAR_CR))
        then
            hashes
        else
            0
    end

fun line_heading_rank_in{n,t:nat | t <= FOLD_TEXT_MAX}{p,e:nat | p <= e; e <= t}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [r:nat | r <= HEADING_MAX] int(r) = let
    val q = line_skip_ws(d, p, e)
in
    line_heading_rank_scan(d, q, e, 0)
end

fun line_heading_rank{n,t:nat | t <= FOLD_TEXT_MAX}{p,e:nat}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [r:nat | r <= HEADING_MAX] int(r) = let
    val t = doc_text_len(d)
in
    if e > t then (
        if p >= t then
            0
        else
            line_heading_rank_in(d, p, t)
    ) else if p >= e then
        0
    else
        line_heading_rank_in(d, p, e)
end

(* Per-line delimiter flags: a BufN holding one byte per line (its logical length
   is the line count). A range of lines is marked through mark_lines,
   which keeps it inside the table, so no line index is checked per access. *)

(* The line holding the last byte of [st, en), or the line of st when the range
   holds at most one byte (the line of max(st, en - 1)): byte en - 1 sits on
   the line before l exactly when en starts line l > 0. *)
fun last_line_of{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: DocPos, en: DocPos):<1> DocLine =
    if en <= st then
        doc_line_of(d, st)
    else let
        val l = doc_line_of(d, en)
    in
        if l <= 0 then
            l
        else if doc_line_start(d, l) = en then
            l - 1
        else
            l
    end

(* The delimiter table holds one flag per line of the L lines (L <= its
   capacity), and a line index is below L, so the range after the opening line
   is proven inside the table. *)
fun collect_one_delimited{n,t:nat}{c:nat}{L:nat | L <= c; L <= SZ_MAX}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    regions: &FoldTable >> _,
    rejected: &FoldRejections >> _,
    delim_buf: !BufN(c),
    nlines: int(L)
):<1> void = let
    val k = doc_node_kind_at(d, i)
in
    if not(is_delimited_block(k)) then
        ()
    else let
        val st = doc_node_start_at(d, i)
        val l_st = doc_line_of(d, st)
        val l_en = last_line_of(d, st, doc_node_end_at(d, i))
    in
        if l_en <= l_st then
            ()
        else if l_en < nlines then let
            val fend = l_en + 1
            val () = mark_lines(delim_buf, l_st + 1, fend)
        in
            fold_region_append(
                regions,
                rejected,
                @{owner = l_st, fend = fend, offset = doc_line_start(d, l_st), kind = FR_DELIMITED}
            )
        end else
            ()
    end
end

(* Each step visits one node: node n - left, so the metric is the nodes left and
   the index is a difference of naturals (no bound on n is needed). *)
fun collect_delimited{n,t:nat}{c:nat}{L:nat | L <= c; L <= SZ_MAX}{k:nat | k <= n} .<k>. (
    d: !DocOf(n, t),
    n: int(n),
    left: int(k),
    regions: &FoldTable >> _,
    rejected: &FoldRejections >> _,
    delim_buf: !BufN(c),
    nlines: int(L)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = collect_one_delimited(d, n - left, regions, rejected, delim_buf, nlines)
    in
        collect_delimited(d, n, left - 1, regions, rejected, delim_buf, nlines)
    end
