#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/utf8_encoding.hats"
staload "mem.sats"
staload "airlock.sats"
#include "mem_array.hats"
staload "foundation/arith.sats"
staload "search/results/search_results.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_file_cache.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"

macdef SEARCH_SNIPPET_BEFORE_BYTES = 80
macdef SEARCH_SNIPPET_AFTER_BYTES = 240
macdef SEARCH_VFS_PATH_CAPACITY_BYTES = 512

(* The match word of a file header row: the proven negation of the literal. *)
macdef HEADER_MATCH = arith_neg(1)
macdef STORE_FIRST_SLOTS = 8
macdef STORE_ROWS_VALUE = 33554432

macdef EMPTY_ROW = @{
    match = 0,
    text_offset = 0,
    text_length = 0,
    match_length = 0,
    line = 0,
    column = 0
}

implement is_search_cut(cut) =
    case+ cut of
    | SearchWhole() => false
    | SearchCutShort() => true
    | SearchSourceTooLarge() => true

implement search_store_make() =
    SearchStoreOf(
        mem_array_make_elt<SearchRow>(i2sz(STORE_FIRST_SLOTS), EMPTY_ROW),
        STORE_FIRST_SLOTS,
        0
    )

implement search_store_free(store) = let
    val+ ~SearchStoreOf(rows, slots, count) = store
in
    mem_array_free<SearchRow>(rows, i2sz(slots))
end

implement search_store_count(store) = let
    val+ SearchStoreOf(rows, slots, count) = store
in
    count
end

implement search_store_row(store, row) = let
    val+ SearchStoreOf(rows, slots, count) = store
in
    arrayptr_get_at_gint<SearchRow>(rows, row)
end

(* The slots after a full store of m: twice as many, up to STORE_ROWS. *)
fn more_slots{m:nat | m < STORE_ROWS}(m: int(m)):<> [k:int | m < k; k <= STORE_ROWS] int(k) =
    if 2 * m + 1 <= STORE_ROWS_VALUE then
        2 * m + 1
    else
        STORE_ROWS_VALUE

(* The row behind the r rows held: written in place, so a row allocates nothing while a slot is
   free. *)
fn store_push{r:nat | r < STORE_ROWS}(
    store: !SearchStoreOf(r) >> SearchStoreOf(r + 1),
    row: SearchRow
):<1> void = let
    val+ @SearchStoreOf(rows, slots, count) = store
in
    if count < slots then let
        val () = arrayptr_set_at_gint<SearchRow>(rows, count, row)
        val () = count := count + 1
        prval () = fold@(store)
    in
    end else let
        val more = more_slots(slots)
        val () = rows := mem_array_grow<SearchRow>(rows, i2sz(slots), i2sz(more), EMPTY_ROW)
        val () = arrayptr_set_at_gint<SearchRow>(rows, count, row)
        val () = slots := more
        val () = count := count + 1
        prval () = fold@(store)
    in
    end
end

(* The scan over a source: o bytes are passed, ln newlines were seen and the last line starts at
   ls; both lie inside the bytes passed. *)
typedef ResultCursorAt(o:int) = [ln,ls:nat | ls <= o; ln <= o] @{
    offset = int(o),
    line = int(ln),
    lineStart = int(ls)
}

(* The bytes [start, stop) of source behind the text; the offset they start at. *)
fn text_append{c,s,f:nat | s <= f; f <= c}(
    source: !BufN(c),
    start: int(s),
    stop: int(f),
    text: &Buf >> _
):<1> Sz = let
    val offset = buf_len(text)
    val () =
        if start < stop then
            buf_append_range(text, source, start, stop - start)
        else
            ()
in
    offset
end

(* A scan over the source: o + k <= m <= c, so every byte read is in range. *)
fun cursor{c:nat | c <= SZ_MAX}{o,k,ln,ls:nat | o + k <= c; ls <= o; ln <= o} .<k>. (
    left: int(k),
    source: !BufN(c),
    o: int(o),
    line: int(ln),
    line_start: int(ls)
):<> ResultCursorAt(o + k) =
    if left = 0 then
        @{offset = o, line = line, lineStart = line_start}
    else if bufn_get(source, o) = CHAR_LF then
        cursor(left - 1, source, o + 1, line + 1, o + 1)
    else
        cursor(left - 1, source, o + 1, line, line_start)

(* Up to k continuation bytes (0x80..0xBF) from at, never past limit: the start of a snippet
   moves left over none, its end moves right over them. *)
fun aligned_run{c,at,limit,k:nat | limit <= c; c <= SZ_MAX} .<k>. (
    left: int(k),
    source: !BufN(c),
    at: int(at),
    limit: int(limit)
):<> [r:nat | at <= r; r <= limit || r == at] int(r) =
    if left = 0 then
        at
    else if at >= limit then
        at
    else let
        val byte = bufn_get(source, at)
    in
        if byte >= UTF8_CONTINUATION_BASE andalso byte <= UTF8_CONTINUATION_LIMIT then
            aligned_run(left - 1, source, at + 1, limit)
        else
            at
    end

fn min_nat{a,b:nat}(a: int(a), b: int(b)):<> [c:nat | c <= a; c <= b] int(c) =
    if a < b then a else b

(* clamp: the snippet window starts at byte 0 when the match is nearer the start than the lead-in *)
fn lead_in{o:nat}(o: int(o)):<> [s:nat | s <= o] int(s) =
    if o >= SEARCH_SNIPPET_BEFORE_BYTES then
        o - SEARCH_SNIPPET_BEFORE_BYTES
    else
        0

(* The end of the window before it is aligned: at most 240 bytes after the match. *)
fn lead_out{f,m:nat | f <= m; m <= SZ_MAX}(
    finish: int(f),
    length: int(m)
):<> [e:nat | f <= e; e <= m] int(e) =
    if finish <= length - SEARCH_SNIPPET_AFTER_BYTES then
        finish + SEARCH_SNIPPET_AFTER_BYTES
    else
        length

(* The row of the match [state.offset, finish) of the source: its snippet starts at
   most 80 bytes before the match and ends at most 240 bytes after it, both moved off the middle
   of a UTF-8 sequence. *)
fn snippet_row{c,m,o,f:nat | m <= c; c <= SZ_MAX; o <= f; f <= m}(
    indexed: !BufN(c),
    length: int(m),
    state: ResultCursorAt(o),
    finish: int(f),
    text: &Buf >> _
):<1> SearchRow = let
    val at = state.offset
    val [ln:int,ls:int] (line, line_start) =
        (@(state.line, state.lineStart): [ln,ls:nat | ls <= o; ln <= o] @(int(ln), int(ls)))
    val start = aligned_run(UTF8_MAX_SEQUENCE_BYTES, indexed, lead_in(at), at)
    val raw_en = lead_out(finish, length)
    val stop = aligned_run(
        UTF8_MAX_SEQUENCE_BYTES,
        indexed,
        raw_en,
        min_nat(length, raw_en + UTF8_MAX_SEQUENCE_BYTES)
    )
    val offset = text_append(indexed, start, stop, text)
in
    @{
        match = at - start,
        text_offset = offset,
        text_length = stop - start,
        match_length = finish - at,
        line = line,
        column = at - line_start
    }
end

(* The ranges buffer holds words 2i and 2i + 1 for i < n (8*n <= rc): a match inside the source,
   in the order of their starts. A range that is not one (none the collector writes) ends the
   file's rows. *)
fun emit_ranges
    {c,m,rc,n,i,o,r,p:nat |
        m <= c;
        c <= SZ_MAX;
        rc <= SZ_MAX;
        8 * n <= rc;
        i <= n;
        o <= m;
        r + p <= STORE_ROWS
    }
    .<n-i>.
(
    indexed: !BufN(c),
    length: int(m),
    ranges: !BufN(rc),
    n: int(n),
    i: int(i),
    state: ResultCursorAt(o),
    text: &Buf >> _,
    store: !SearchStoreOf(r) >> SearchStoreOf(q),
    room: int(p)
):<1> #[q:int | r <= q; q <= r + p] void =
    if i >= n then
        ()
    else if room = 0 then
        ()
    else let
        val at = bufn_get32(ranges, 2 * i + LITERAL_RANGE_START)
        val finish = bufn_get32(ranges, 2 * i + LITERAL_RANGE_FINISH)
    in
        if at < state.offset then
            ()
        else if finish < at then
            ()
        else if finish > length then
            ()
        else let
            val next = cursor(at - state.offset, indexed, state.offset, state.line, state.lineStart)
            val row = snippet_row(indexed, length, next, finish, text)
            val () = store_push(store, row)
        in
            emit_ranges(indexed, length, ranges, n, i + 1, next, text, store, room - 1)
        end
    end

(* The rows of the count ranges the buffer holds (the collector reserved them); the emitted
   prefix is bounded by both. *)
fn emit_checked{c,m,rc,k,r,p:nat | m <= c; c <= SZ_MAX; rc <= SZ_MAX; r + p <= STORE_ROWS}(
    indexed: !BufN(c),
    length: int(m),
    ranges: !BufN(rc),
    count: int(k),
    text: &Buf >> _,
    store: !SearchStoreOf(r) >> SearchStoreOf(q),
    room: int(p)
):<1> #[q:int | r <= q; q <= r + p] void =
    emit_ranges(
        indexed,
        length,
        ranges,
        min_nat(count, bufn_capacity(ranges) / 8),
        0,
        @{offset = 0, line = 0, lineStart = 0},
        text,
        store,
        room
    )

(* The file header row at r, then the rows of its matches. The header's count of them is written
   where the rows are published. *)
fn store_file
    {c,m,pc,rc,k,r,p:nat |
        m <= c;
        c <= SZ_MAX;
        pc <= SZ_MAX;
        rc <= SZ_MAX;
        p >= 2;
        p <= RESULT_ROWS;
        r + p <= STORE_ROWS
    }
(
    indexed: !BufN(c),
    length: int(m),
    path: !BufN(pc),
    ranges: !BufN(rc),
    count: int(k),
    room: int(p),
    text: &Buf >> _,
    store: !SearchStoreOf(r) >> SearchStoreOf(r + e)
):<1> #[e:nat | e <= p] SearchStored(e) = let
    val before = search_store_count(store)
    val path_length = bufn_len(path)
    val offset = text_append(path, 0, path_length, text)
    val header: SearchRow = @{
        match = HEADER_MATCH,
        text_offset = offset,
        text_length = path_length,
        match_length = 0,
        line = 0,
        column = 0
    }
    val () = store_push(store, header)
    val () = emit_checked(indexed, length, ranges, count, text, store, room - 1)
    val n = search_store_count(store) - before - 1
in
    @{
        rows = n + 1,
        result = @{
            matches = n,
            cut =
                if n < count then
                    SearchCutShort()
                else
                    SearchWhole()
        }
    }
end

implement search_ranges_store(source, path, ranges, count, room, text, store) =
    if room < 2 then
        @{rows = 0, result = @{matches = 0, cut = SearchCutShort()}}
    else let
        val () = buf_index_borrow(source)
        val () = buf_index_borrow(path)
        val () = buf_index_var(ranges)
        val stored = store_file(source, bufn_len(source), path, ranges, count, room, text, store)
        val () = buf_unindex_var(ranges)
        val () = buf_unindex_borrow(path)
        val () = buf_unindex_borrow(source)
    in
        stored
    end

(* The result of a file without a match, or not searched at all. *)
fn unmatched(source: LiteralSource):<> SearchAppendResult =
    case+ source of
    | LiteralSearched() => @{matches = 0, cut = SearchWhole()}
    | LiteralSourceTooLarge() => @{matches = 0, cut = SearchSourceTooLarge()}

implement search_store_matches(source, path, pattern, room, text, store) = let
    var ranges = buf_make(0)
    val found = literal_collect(pattern, source, ranges, SEARCH_RESULT_LIMIT + 1)
    val count = found.count
in
    if count = 0 then let
        val () = buf_free(ranges)
    in
        @{rows = 0, result = unmatched(found.source)}
    end else let
        val stored = search_ranges_store(source, path, ranges, count, room, text, store)
        val () = buf_free(ranges)
    in
        stored
    end
end

(* The words of a row in the metadata table. *)
fn meta_words_put{c,a:nat | 16 * a + 16 <= c; c <= SZ_MAX}(
    metadata: !BufN(c),
    at: int(a),
    row: SearchRow,
    shift: SearchShift,
    match_length: Nat
):<!wrt> void = let
    val () = bufn_set32(metadata, 4 * at + SEARCH_RESULT_MATCH, row.match)
    val () = bufn_set32(metadata, 4 * at + SEARCH_RESULT_TEXT, row.text_offset + shift)
    val () = bufn_set32(metadata, 4 * at + SEARCH_RESULT_LENGTH, row.text_length)
in
    bufn_set32(metadata, 4 * at + SEARCH_RESULT_MATCH_LENGTH, match_length)
end

(* The words of a row in the jump table. *)
fn jump_words_put{c,a:nat | 12 * a + 12 <= c; c <= SZ_MAX}(
    jumps: !BufN(c),
    at: int(a),
    file: Nat,
    row: SearchRow
):<!wrt> void = let
    val () = bufn_set32(jumps, 3 * at + SEARCH_JUMP_FILE, file)
    val () = bufn_set32(jumps, 3 * at + SEARCH_JUMP_LINE, row.line)
in
    bufn_set32(jumps, 3 * at + SEARCH_JUMP_COLUMN, row.column)
end

(* The match rows left: store row i goes to table row a. *)
fun rows_put
    {r,i,k,a,cm,cj:nat |
        i + k <= r;
        r <= STORE_ROWS;
        16 * (a + k) <= cm;
        12 * (a + k) <= cj;
        cm <= SZ_MAX;
        cj <= SZ_MAX
    }
    .<k>.
(
    left: int(k),
    store: !SearchStoreOf(r),
    i: int(i),
    file: Nat,
    shift: SearchShift,
    metadata: !BufN(cm),
    jumps: !BufN(cj),
    at: int(a)
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val row = search_store_row(store, i)
        val () = meta_words_put(metadata, at, row, shift, row.match_length)
        val () = jump_words_put(jumps, at, file, row)
    in
        rows_put(left - 1, store, i + 1, file, shift, metadata, jumps, at + 1)
    end

implement search_rows_publish(store, first, count, file, shift, metadata, jumps, at) = let
    val () = buf_index_var(metadata)
    val () = buf_index_var(jumps)
    val () = bufn_reserve(metadata, 16 * (at + count))
    val () = bufn_reserve(jumps, 12 * (at + count))
    val header = search_store_row(store, first)
    val () = meta_words_put(metadata, at, header, shift, count - 1)
    val () = jump_words_put(jumps, at, file, header)
    val () = rows_put(count - 1, store, first + 1, file, shift, metadata, jumps, at + 1)
    val () = bufn_set_len(metadata, 16 * (at + count))
    val () = bufn_set_len(jumps, 12 * (at + count))
    val () = buf_unindex_var(jumps)
in
    buf_unindex_var(metadata)
end

(* The matches of one file in a store of their own, at most room rows. *)
fn matches_stored{c:pos}{p:nat | p <= RESULT_ROWS}(
    source: !Buf,
    path: !Buf,
    ranges: &Buf >> _,
    count: int(c),
    room: int(p),
    text: &Buf >> _
):<1> [k:nat | k <= p] @(SearchStored(k), SearchStoreOf(k)) = let
    val store = search_store_make()
    val stored = search_ranges_store(source, path, ranges, count, room, text, store)
in
    @(stored, store)
end

(* The matches of a file searched on the main thread go to the panel's tables at once; the store
   they pass through is made only for a file that has some. *)
implement search_append_matches(source, path, pattern, file, text, metadata, jumps, rows) = let
    val used = rows
    var ranges: Buf = buf_make(0)
    val found = literal_collect(pattern, source, ranges, SEARCH_RESULT_LIMIT + 1)
    val count = found.count
    val result = (
        if count = 0 then
            unmatched(found.source)
        else let
            val @(stored, store) =
                matches_stored(source, path, ranges, count, SEARCH_RESULT_LIMIT - used, text)
            val k = stored.rows
            val () =
                if k >= 1 then
                    search_rows_publish(store, 0, k, file, 0, metadata, jumps, used)
                else
                    ()
            val () = rows := used + k
            val () = search_store_free(store)
        in
            stored.result
        end
    ): SearchAppendResult
    val () = buf_free(ranges)
in
    result
end

implement search_tab_text(path, tabs) = let
    var text = buf_make(0)
    val found = tabs_copy_doc_text(tabs, path, text)
in
    if found > 0 then
        Some_vt(text)
    else let
        val () = buf_free(text)
    in
        None_vt()
    end
end

implement search_source_need(path) = NeedSourceFile(path, LITERAL_SOURCE_LIMIT_BYTES, SourceAuto())

implement search_source_stamp_need(path) = NeedSourceStamp(path)

implement search_source_read_need(path, stamp) = let
    val which = (
        if stamp.shadow then
            SourceShadow()
        else
            SourceNote()
    ): SourceWhich
in
    NeedSourceFile(path, LITERAL_SOURCE_LIMIT_BYTES, which)
end

implement search_append_read(path, pattern, file, text, metadata, jumps, rows, r) =
    case+ r of
    | ~FileBytes(source) => let
            val result =
                search_append_matches(source, path, pattern, file, text, metadata, jumps, rows)
            val () = buf_free(source)
        in
            result
        end
    | ~FileMissing() => @{matches = 0, cut = SearchCutShort()}
    | ~FileRejected(e) => @{matches = 0, cut = SearchCutShort()}
