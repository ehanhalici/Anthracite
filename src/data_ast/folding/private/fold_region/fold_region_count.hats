(* A table length is a byte count: a negative one is not a table, so it is
   rejected visibly and read as empty. *)
fun table_len(what: string, b: !Buf): [n:nat] int(n) = let
    val [l:int] l = airlock_int(buf_len(b))
in
    if l >= 0 then
        l
    else let
        val () = println!(
            "event=fold_table status=rejected reason=negative_length table=",
            what,
            " value=",
            l
        )
    in
        0
    end
end

implement fold_region_count(regions) = table_len("regions", regions) / FR_ENTRY_BYTES

(* Record r under 16*r + 16 <= m <= capacity: all four words are proven. *)
fun region_at{c,m,r:nat | m <= c; 16 * r + 16 <= m}{f:nat | f < 4}(
    regions: !BufN(c),
    m: int(m),
    r: int(r),
    f: int(f)
): int = bufn_get32(regions, 4 * r + f)

(* The record index comes from the caller (data): a plain branch against the
   table's logical length proves the four words; a record that is not in the
   table is None (the caller handles the miss). *)
fun region_row_in{c:nat}(regions: !BufN(c), idx: int): Option_vt(DocRegion) = let
    val m = bufn_len(regions)
    val [i:int] i = airlock_int(idx)
in
    if i >= 0 then (
        if 16 * i + 16 <= m then
            Some_vt(@{
                owner = region_at(regions, m, i, 0),
                fend = region_at(regions, m, i, 1),
                offset = region_at(regions, m, i, 2),
                kind = region_at(regions, m, i, 3)
            })
        else
            None_vt()
    ) else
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
fun put_region{c,n:nat | 16 * n + 16 <= c}(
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
fun region_append_open{k:nat}(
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

fun fold_region_append(regions: &Buf >> _, owner: int, fend: int, off: int, kind: int): void =
    if igt(fend, iadd(owner, 1)) then let
        val n = fold_region_count(regions)
        val () = region_append_open(regions, n, owner, fend, off, kind)
    in
    end else
        ()

(* The first record from r whose word f equals v, or ~1; the metric is the bytes
   left, so no index is checked. *)
fun region_find_at{c,m,r:nat | m <= c; 16 * r <= m}{f:nat | f < 4} .<m-16*r>. (
    regions: !BufN(c),
    m: int(m),
    r: int(r),
    f: int(f),
    v: int
): [q:int | q >= ~1] int(q) =
    if 16 * r + 16 <= m then (
        if ieq(region_at(regions, m, r, f), v) then
            r
        else
            region_find_at(regions, m, r + 1, f, v)
    ) else
        ~1

fun region_find{f:nat | f < 4}(
    regions: &Buf >> _,
    f: int(f),
    v: int
): [q:int | q >= ~1] int(q) = let
    val () = buf_index_var(regions)
    val m = bufn_len(regions)
    val r = region_find_at(regions, m, 0, f, v)
    val () = buf_unindex_var(regions)
in
    r
end

implement fold_region_of_line(regions, line) = region_find(regions, 0, line)

implement fold_region_find_by_offset(regions, off) = region_find(regions, 2, off)

(* The line scans below walk the bytes [p, e) with e <= t proven; the wrappers
   parse the plain line bounds once: a range that is empty, starts below 0 or
   at/after the end of the text stops the scan (its empty-range result), and an
   end past the text is the end of the text. *)
fun line_skip_ws{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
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

fun line_visual_indent_scan{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    col: int
): int =
    if p >= e then
        col
    else let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_SPACE) then
            line_visual_indent_scan(d, p + 1, e, iadd(col, 1))
        else if ieq(b, CHAR_TAB) then
            line_visual_indent_scan(d, p + 1, e, iadd(col, TAB_WIDTH_SPACES))
        else
            col
    end

fun line_visual_indent{n,t:nat}(d: !DocOf(n, t), p0: int, en0: int): int = let
    val t = doc_text_len(d)
    val [p:int] p = airlock_int(p0)
    val [e:int] e = airlock_int(en0)
in
    if p < 0 then
        0
    else if e > t then (
        if p >= t then
            0
        else
            line_visual_indent_scan(d, p, t, 0)
    ) else if p >= e then
        0
    else
        line_visual_indent_scan(d, p, e, 0)
end

fun line_is_empty_scan{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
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

fun line_is_empty{n,t:nat}(d: !DocOf(n, t), p0: int, en0: int): bool = let
    val t = doc_text_len(d)
    val [p:int] p = airlock_int(p0)
    val [e:int] e = airlock_int(en0)
in
    if p < 0 then
        true
    else if e > t then (
        if p >= t then
            true
        else
            line_is_empty_scan(d, p, t)
    ) else if p >= e then
        true
    else
        line_is_empty_scan(d, p, e)
end

fun line_heading_rank_scan{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    hashes: int
): int =
    if p >= e then (
        if igt(hashes, 0) andalso ile(hashes, MAX_HEADING_LEVEL) then
            hashes
        else
            0
    ) else let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, CHAR_HASH) then
            line_heading_rank_scan(d, p + 1, e, iadd(hashes, 1))
        else if igt(hashes, 0)
            andalso ile(hashes, MAX_HEADING_LEVEL)
            andalso (ieq(b, CHAR_SPACE)
                orelse ieq(b, CHAR_TAB)
                orelse ieq(b, CHAR_LF)
                orelse ieq(b, CHAR_CR))
        then
            hashes
        else
            0
    end

fun line_heading_rank_in{n,t:nat}{p,e:nat | p <= e; e <= t}(
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): int = let
    val q = line_skip_ws(d, p, e)
in
    line_heading_rank_scan(d, q, e, 0)
end

fun line_heading_rank{n,t:nat}(d: !DocOf(n, t), st: int, en: int): int = let
    val t = doc_text_len(d)
    val [p:int] p = airlock_int(st)
    val [e:int] e = airlock_int(en)
in
    if p < 0 then
        0
    else if e > t then (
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

fun collect_one_delimited{n,t:nat}{c:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    regions: &Buf >> _,
    delim_buf: !BufN(c)
): void = let
    val k = doc_node_kind_at(d, i)
in
    if check_node_delimited(k) then let
        val st = doc_node_start_at(d, i)
        val en = doc_node_end_at(d, i)
        val l_st = doc_line_of(d, st)
        val l_en = doc_line_of(d, imax(st, isub(en, 1)))
    in
        if igt(l_en, l_st) then let
            val fend = iadd(l_en, 1)
            val marked = mark_hidden_lines(delim_buf, iadd(l_st, 1), fend)
        in
            if marked then
                fold_region_append(regions, l_st, fend, doc_line_start(d, l_st), FR_DELIMITED)
            else
                ()
        end else
            ()
    end else
        ()
end

(* Each step visits one node of the n. *)
fun collect_delimited{n,t:nat}{c:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    regions: &Buf >> _,
    delim_buf: !BufN(c)
): void =
    if i >= n then
        ()
    else let
        val () = collect_one_delimited(d, i, regions, delim_buf)
    in
        collect_delimited(d, n, i + 1, regions, delim_buf)
    end

(* StackFrame structure layout (4 32-bit words = 16 bytes):
 * [0]: line (owner line)
 * [1]: ind  (indentation level in spaces)
 * [2]: rank (heading rank 1..6, or 0 for indent)
 * [3]: last (furthest line in scope)
 *)
macdef STACK_FLD_LINE = 0
macdef STACK_FLD_IND = 1
macdef STACK_FLD_RANK = 2
macdef STACK_FLD_LAST = 3
macdef STACK_FRAME_WORDS = 4
macdef SIZEOF_STACKFRAME = STACK_FRAME_WORDS * BYTES_PER_WORD

fun stack_frame_count(stk: !Buf): [n:nat] int(n) = table_len("stack", stk) / SIZEOF_STACKFRAME

fun stack_is_empty(stk: !Buf): bool = ilt(buf_len(stk), SIZEOF_STACKFRAME)

fun stack_top_base_word(stk: !Buf): int = let
    val len = buf_len(stk)
in
    if ilt(len, SIZEOF_STACKFRAME) then
        ~1
    else
        isub(idiv(len, BYTES_PER_WORD), STACK_FRAME_WORDS)
end

(* Frame f: words 4f..4f+3; capacity c holds f+1 frames. *)
fun put_frame{c,f:nat | 16 * f + 16 <= c}(
    stk: !BufN(c),
    f: int(f),
    line: int,
    ind: int,
    rank: int,
    last: int
): void = let
    val () = bufn_set32(stk, 4 * f + STACK_FLD_LINE, line)
    val () = bufn_set32(stk, 4 * f + STACK_FLD_IND, ind)
    val () = bufn_set32(stk, 4 * f + STACK_FLD_RANK, rank)
in
    bufn_set32(stk, 4 * f + STACK_FLD_LAST, last)
end

(* Growth goes through bufn_reserve: the capacity after it is a static index, so
   the frame write is proven. *)
fun stack_frame_open{f:nat}(
    stk: &Buf >> _,
    f: int(f),
    line: int,
    ind: int,
    rank: int,
    last: int
): void = let
    val () = buf_index_var(stk)
    val () = bufn_reserve(stk, 16 * f + 16)
    val () = put_frame(stk, f, line, ind, rank, last)
    val () = bufn_set_len(stk, 16 * f + 16)
    val () = buf_unindex_var(stk)
in
end

fun stack_push(stk: &Buf >> _, line: int, ind: int, rank: int, last: int): void = let
    val frames = stack_frame_count(stk)
    val () = stack_frame_open(stk, frames, line, ind, rank, last)
in
end
