(* A table length is a byte count: buf_len is a natural number by its type. *)
implement fold_region_count(regions) = buf_len(regions) / FR_RECORD_BYTES

(* The used length of a region table when its records stay within
   FR_RECORDS_MAX (every record offset then fits an int), else ~1: a table that
   large is not a fold table. The one size check per table access. *)
fun region_table_len{c:nat}(
    regions: !BufN(c)
): [m:int | m >= ~1; m <= c; m <= 16 * FR_RECORDS_MAX] int(m) = let
    val m = bufn_len(regions)
in
    if m <= 16 * FR_RECORDS_MAX_VALUE then m else ~1
end

(* Record r under 16*r + 16 <= m <= capacity: all four words are proven. *)
fun region_at{c,m,r:nat | m <= c; 16 * r + 16 <= m; m <= 16 * FR_RECORDS_MAX}{f:nat | f < 4}(
    regions: !BufN(c),
    m: int(m),
    r: int(r),
    f: int(f)
): int = bufn_get32(regions, 4 * r + f)

(* The record index comes from the caller (data): a plain branch against the
   table's logical length proves the four words; a record that is not in the
   table is None (the caller handles the miss). *)
fun region_row_in{c:nat}(regions: !BufN(c), idx: int): Option_vt(DocRegion) = let
    val m = region_table_len(regions)
    val [i:int] i = airlock_int(idx)
in
    if i < 0 then
        None_vt()
    else if m < 0 then
        None_vt()
    else if i < m / FR_RECORD_BYTES then
        Some_vt(@{
            owner = region_at(regions, m, i, 0),
            fend = region_at(regions, m, i, 1),
            offset = region_at(regions, m, i, 2),
            kind = region_at(regions, m, i, 3)
        })
    else
        None_vt()
end

implement fold_region_row(regions, idx) = let
    val () = buf_index_var(regions)
    val v = region_row_in(regions, idx)
    val () = buf_unindex_var(regions)
in
    v
end

(* Record n of the table: words 4n..4n+3; capacity c holds n+1 records. *)
fun put_region{c,n:nat | 16 * n + 16 <= c; n < FR_RECORDS_MAX}(
    regions: !BufN(c),
    n: int(n),
    owner: int,
    fend: int,
    off: int,
    kind: int
): void = let
    val () = bufn_set32(regions, 4 * n + FR_OWNER, owner)
    val () = bufn_set32(regions, 4 * n + FR_END, fend)
    val () = bufn_set32(regions, 4 * n + FR_OFFSET, off)
in
    bufn_set32(regions, 4 * n + FR_KIND, kind)
end

(* The table grows through bufn_reserve, whose result capacity is a static
   index, so the record write is proven (no overflow path). *)
fun region_append_open{k:nat | k < FR_RECORDS_MAX}(
    regions: &Buf >> _,
    k: int(k),
    owner: int,
    fend: int,
    off: int,
    kind: int
): void = let
    val () = buf_index_var(regions)
    val () = bufn_reserve(regions, 16 * k + 16)
    val () = put_region(regions, k, owner, fend, off, kind)
    val () = bufn_set_len(regions, 16 * k + 16)
    val () = buf_unindex_var(regions)
in
end

(* A record past FR_RECORDS_MAX is rejected visibly: the table keeps what it holds. *)
fun fold_region_append{o,e:nat | e <= SZ_MAX}(
    regions: &Buf >> _,
    owner: int(o),
    fend: int(e),
    off: int,
    kind: int
): void =
    if fend - 1 > owner then let
        val n = fold_region_count(regions)
    in
        if n < FR_RECORDS_MAX_VALUE then
            region_append_open(regions, n, owner, fend, off, kind)
        else
            fold_rejected("fold_table", "too_many_regions", "owner", owner)
    end else
        ()

(* The first record from r whose word f equals v, or ~1; the metric is the bytes
   left, so no index is checked. *)
fun region_find_at
    {c,m,r:nat | m <= c; 16 * r <= m; m <= 16 * FR_RECORDS_MAX}
    {f:nat | f < 4}
    .<m-16*r>.
(regions: !BufN(c), m: int(m), r: int(r), f: int(f), v: int): [q:int | q >= ~1] int(q) =
    if 16 * r + 16 <= m then (
        if ieq(region_at(regions, m, r, f), v) then
            r
        else
            region_find_at(regions, m, r + 1, f, v)
    ) else
        ~1

fun region_find_in{c:nat}{f:nat | f < 4}(
    regions: !BufN(c),
    f: int(f),
    v: int
): [q:int | q >= ~1] int(q) = let
    val m = region_table_len(regions)
in
    if m >= 0 then
        region_find_at(regions, m, 0, f, v)
    else
        ~1
end

fun region_find{f:nat | f < 4}(
    regions: &Buf >> _,
    f: int(f),
    v: int
): [q:int | q >= ~1] int(q) = let
    val () = buf_index_var(regions)
    val r = region_find_in(regions, f, v)
    val () = buf_unindex_var(regions)
in
    r
end

implement fold_region_of_line(regions, line) = region_find(regions, 0, line)

implement fold_region_find_by_offset(regions, off) = region_find(regions, 2, off)

(* The line scans below walk the bytes [p, e) with e <= t <= FOLD_TEXT_MAX
   proven; the wrappers take the line bounds as natural numbers: a range that
   is empty or starts at/after the end of the text stops the scan (its
   empty-range result), and an end past the text is the end of the text. *)
fun line_skip_ws{n,t:nat | t <= FOLD_TEXT_MAX}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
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
(d: !DocOf(n, t), p: int(p), e: int(e), col: int(col)): [r:nat] int(r) =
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
): [r:nat] int(r) = let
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
): bool =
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
): bool = let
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
(d: !DocOf(n, t), p: int(p), e: int(e), hashes: int(h)): [r:nat | r <= HEADING_MAX] int(r) =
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
): [r:nat | r <= HEADING_MAX] int(r) = let
    val q = line_skip_ws(d, p, e)
in
    line_heading_rank_scan(d, q, e, 0)
end

fun line_heading_rank{n,t:nat | t <= FOLD_TEXT_MAX}{p,e:nat}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [r:nat | r <= HEADING_MAX] int(r) = let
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
   is the line count). A range of lines is marked through mark_hidden_lines,
   which keeps it inside the table, so no line index is checked per access. *)

fun check_node_delimited(k: NodeKind): bool =
    is_kind(k, KCode) orelse is_kind(k, KQuote) orelse is_kind(k, KCallout) orelse is_kind(k, KFm)

(* The line holding the last byte of [st, en), or the line of st when the range
   holds at most one byte (the line of max(st, en - 1)): byte en - 1 sits on
   the line before l exactly when en starts line l > 0. Only comparisons touch
   the plain offsets. *)
fun last_line_of{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: int, en: int): [l:nat] int(l) =
    if en <= st then
        doc_line_of(d, st)
    else let
        val l = doc_line_of(d, en)
    in
        if l > 0 then
            (if ieq(doc_line_start(d, l), en) then l - 1 else l)
        else
            l
    end

(* The delimiter table holds one flag per line of the L lines (L <= its
   capacity), and a line index is below L, so the range after the opening line
   is proven inside the table. *)
fun collect_one_delimited{n,t:nat}{c:nat}{L:nat | L <= c; L <= SZ_MAX}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    regions: &Buf >> _,
    delim_buf: !BufN(c),
    nlines: int(L)
): void = let
    val k = doc_node_kind_at(d, i)
in
    if check_node_delimited(k) then let
        val st = doc_node_start_at(d, i)
        val l_st = doc_line_of(d, st)
        val l_en = last_line_of(d, st, doc_node_end_at(d, i))
    in
        if l_en > l_st then (
            if l_en < nlines then let
                val fend = l_en + 1
                val () = mark_lines(delim_buf, l_st + 1, fend)
            in
                fold_region_append(regions, l_st, fend, doc_line_start(d, l_st), FR_DELIMITED)
            end else
                ()
        ) else
            ()
    end else
        ()
end

(* Each step visits one node: node n - left, so the metric is the nodes left and
   the index is a difference of naturals (no bound on n is needed). *)
fun collect_delimited{n,t:nat}{c:nat}{L:nat | L <= c; L <= SZ_MAX}{k:nat | k <= n} .<k>. (
    d: !DocOf(n, t),
    n: int(n),
    left: int(k),
    regions: &Buf >> _,
    delim_buf: !BufN(c),
    nlines: int(L)
): void =
    if left = 0 then
        ()
    else let
        val () = collect_one_delimited(d, n - left, regions, delim_buf, nlines)
    in
        collect_delimited(d, n, left - 1, regions, delim_buf, nlines)
    end
