#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "effect/need.sats"
staload "search/literal/literal_search.sats"
staload "search/literal/literal_work.sats"

(* The query holds m bytes inside its capacity q and the failure table 4*m
   bytes inside f (both proven when the pattern is built); a state s is a
   position in the query. next_state returns at most s + 1 and at most m, which
   the scan uses to bound a match start. A failure word outside [0, s) cannot
   come from build_failure; it restarts the match at 0 (no spurious match). *)
fun next_state{q,m,f,n,s:nat | m <= q; 4 * m <= f} .<n>. (
    fuel: int(n),
    query: !BufN(q),
    failure: !BufN(f),
    m: int(m),
    state: int(s),
    byte: int
): [r:nat | r <= s + 1; r <= m] int(r) =
    if state >= m then
        0
    else if ieq(bufn_get(query, state), byte) then
        state + 1
    else if state = 0 then
        0
    else if fuel = 0 then
        0
    else let
        val w = airlock_int(bufn_get32(failure, state - 1))
    in
        if w >= 0 then (
            if w < state then
                next_state(fuel - 1, query, failure, m, w, byte)
            else
                0
        ) else
            0
    end

fun build_failure{q,m,f,i,s:nat | m <= q; 4 * m <= f; i <= m} .<m-i>. (
    query: !BufN(q),
    failure: !BufN(f),
    m: int(m),
    i: int(i),
    state: int(s)
): void =
    if i >= m then
        ()
    else let
        val next = next_state(m + 1, query, failure, m, state, bufn_get(query, i))
        val () = bufn_set32(failure, i, next)
    in
        build_failure(query, failure, m, i + 1, next)
    end

fun pattern_built{q,m:nat | m <= q}(
    table: LiteralTable,
    query: BufN(q),
    m: int(m)
): LiteralPattern = let
    val failure = bufn_make(4 * m + 4)
    val () = (
        if m >= 1 then
            build_failure(query, failure, m, 1, 0)
        else
            ()
    )
in
    LiteralPattern(table, query, m, failure)
end

fun pattern_open{q:nat}(table: LiteralTable, query: BufN(q)): LiteralPattern = let
    val m = bufn_len(query)
in
    pattern_built(table, query, m)
end

fun fold_query(
    table: !LiteralTable,
    source: !Buf,
    query: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _
): void = let
    val+ LiteralTable(tb, e) = table
in
    literal_fold(tb, e, source, query, starts, ends)
end

fun pattern(table: LiteralTable, source: !Buf): LiteralPattern = let
    var query = buf_make(0)
    var starts = buf_make(0)
    var ends = buf_make(0)
    val () = fold_query(table, source, query, starts, ends)
    val () = buf_free(starts)
    val () = buf_free(ends)
in
    pattern_open(table, buf_index_open(query))
end

implement literal_pattern_need(query, path) =
    if igt(buf_len(query), LITERAL_QUERY_LIMIT_BYTES) then
        None_vt()
    else
        Some_vt(NeedFile(need_path(path), SEARCH_CASE_LIMIT_BYTES))

implement literal_pattern_from(query, map) =
    case+ answer_file(map) of
    | ~FileMissing() => None_vt()
    | ~FileRejected(e) => None_vt()
    | ~FileBytes(raw) => (
            case+ literal_case_open(raw) of
            | ~None_vt() => None_vt()
            | ~Some_vt(table) => Some_vt(pattern(table, query))
        )

implement literal_pattern_free(p) = let
    val+ ~LiteralPattern(table, query, m, failure) = p
    val+ ~LiteralTable(tb, e) = table
    val () = bufn_free(tb)
    val () = bufn_free(query)
in
    bufn_free(failure)
end

implement literal_pattern_release(p) =
    case+ p of
    | ~None_vt() => ()
    | ~Some_vt(pattern) => literal_pattern_free(pattern)

(* Matches fill the ranges buffer: l result slots (8*l bytes) fit its capacity
   rc (bufn_reserve proves it); every slot written below is cnt < l. After a
   match at i the state is at most i + 1, so the match start i + 1 - m is a
   valid index. The state after a match is the border of the whole query; one
   outside [0, i + 1] cannot come from build_failure and restarts at 0. *)
fun after_match{f,m,i:nat | 4 * m <= f; 1 <= m}(
    failure: !BufN(f),
    m: int(m),
    i: int(i)
): [r:nat | r <= i + 1] int(r) = let
    val w = airlock_int(bufn_get32(failure, m - 1))
in
    if w >= 0 then
        (if w <= i + 1 then w else 0)
    else
        0
end

fun scan
    {q,m,f,tc,sc,ec,rc,n,l,i,cnt,st:nat |
        m <= q;
        4 * m <= f;
        1 <= m;
        n <= tc;
        4 * n <= sc;
        4 * n <= ec;
        8 * l <= rc;
        i <= n;
        cnt <= l;
        st <= i
    }
    .<n-i>.
(
    query: !BufN(q),
    failure: !BufN(f),
    m: int(m),
    text: !BufN(tc),
    starts: !BufN(sc),
    ends: !BufN(ec),
    n: int(n),
    ranges: !BufN(rc),
    l: int(l),
    i: int(i),
    state: int(st),
    cnt: int(cnt)
): [r:nat | r <= l] int(r) =
    if i >= n then
        cnt
    else if cnt >= l then
        cnt
    else let
        val next = next_state(m + 1, query, failure, m, state, bufn_get(text, i))
    in
        if next = m then let
            val () = bufn_set32(ranges, 2 * cnt, bufn_get32(starts, i + 1 - m))
            val () = bufn_set32(ranges, 2 * cnt + 1, bufn_get32(ends, i))
        in
            scan(
                query,
                failure,
                m,
                text,
                starts,
                ends,
                n,
                ranges,
                l,
                i + 1,
                after_match(failure, m, i),
                cnt + 1
            )
        end else
            scan(query, failure, m, text, starts, ends, n, ranges, l, i + 1, next, cnt)
    end

(* The scanned prefix is the part covered by the text and by both position
   tables (4 bytes per text byte); the three always agree. *)
fun min_nat{a,b:nat}(a: int(a), b: int(b)): [c:nat | c <= a; c <= b] int(c) = if a < b then a else b

fun collect_run{q,m,f,tc,sc,ec,rc,l:nat | m <= q; 4 * m <= f; 1 <= m; 8 * l <= rc}(
    query: !BufN(q),
    failure: !BufN(f),
    m: int(m),
    text: !BufN(tc),
    starts: !BufN(sc),
    ends: !BufN(ec),
    ranges: !BufN(rc),
    l: int(l)
): [r:nat | r <= l] int(r) = let
    val n = min_nat(
        min_nat(bufn_len(text), bufn_len(starts) / WORD32_BYTES),
        bufn_len(ends) / WORD32_BYTES
    )
in
    scan(query, failure, m, text, starts, ends, n, ranges, l, 0, 0, 0)
end

fun collect_open{q,m,f,l:nat | m <= q; 4 * m <= f; 1 <= m}(
    query: !BufN(q),
    failure: !BufN(f),
    m: int(m),
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _,
    ranges: &Buf >> _,
    l: int(l)
): [r:nat | r <= l] int(r) = let
    val () = buf_index_var(text)
    val () = buf_index_var(starts)
    val () = buf_index_var(ends)
    val () = buf_index_var(ranges)
    val () = bufn_reserve(ranges, 8 * l)
    val count = collect_run(query, failure, m, text, starts, ends, ranges, l)
    val () = buf_unindex_var(text)
    val () = buf_unindex_var(starts)
    val () = buf_unindex_var(ends)
    val () = buf_unindex_var(ranges)
in
    count
end

fun collect_any{q,m,f,l:nat | m <= q; 4 * m <= f}(
    query: !BufN(q),
    failure: !BufN(f),
    m: int(m),
    text: &Buf >> _,
    starts: &Buf >> _,
    ends: &Buf >> _,
    ranges: &Buf >> _,
    l: int(l)
): [r:nat | r <= l] int(r) =
    if m = 0 then
        0
    else
        collect_open(query, failure, m, text, starts, ends, ranges, l)

fun collect_folded{l:nat | l <= 4096}(
    p: !LiteralPattern,
    source: !Buf,
    ranges: &Buf >> _,
    limit: int(l)
): [r:int | r >= ~1; r <= 4096] int(r) = let
    val+ LiteralPattern(table, query, m, failure) = p
    var text = buf_make(0)
    var starts = buf_make(0)
    var ends = buf_make(0)
    val () = fold_query(table, source, text, starts, ends)
    val () = buf_ensure(ranges, imul(imul(limit, LITERAL_RANGE_WORDS), WORD32_BYTES))
    val count = collect_any(query, failure, m, text, starts, ends, ranges, limit)
    val fitted = buf_set_len_checked(ranges, imul(imul(count, LITERAL_RANGE_WORDS), WORD32_BYTES))
    val () = buf_free(text)
    val () = buf_free(starts)
    val () = buf_free(ends)
in
    if fitted then
        count
    else let
        val () = println!("event=literal_collect status=rejected reason=ranges_do_not_fit")
    in
        ~1
    end
end

implement literal_collect(p, source, ranges, limit) = let
    val () = buf_clear(ranges)
    val l = airlock_int(limit)
in
    if igt(buf_len(source), LITERAL_SOURCE_LIMIT_BYTES) then let
        val () = println!("event=literal_collect status=rejected reason=source_too_large")
    in
        ~1
    end else if l < 0 then let
        val () = println!("event=literal_collect status=rejected reason=negative_limit value=", l)
    in
        ~1
    end else if l > 4096 then let
        val () = println!("event=literal_collect status=rejected reason=limit_too_large value=", l)
    in
        ~1
    end else
        collect_folded(p, source, ranges, l)
end
