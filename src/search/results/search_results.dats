#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/utf8_encoding.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "search/results/search_results.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_file_cache.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"

macdef SEARCH_SNIPPET_BEFORE_BYTES = 80
macdef SEARCH_SNIPPET_AFTER_BYTES = 240
macdef SEARCH_VFS_PATH_CAPACITY_BYTES = 512

(* SEARCH_RESULT_LIMIT as a static number: the rows shown never pass it. *)
stadef RESULT_ROWS = 200

(* The match word of a file header row: the proven negation of the literal. *)
macdef HEADER_MATCH = arith_neg(1)

(* The scan over a source of m bytes: o bytes are passed, ln newlines were seen and the last
   line starts at ls; all of them lie inside the source. *)
typedef ResultCursorOf(m:int) = [o,ln,ls:nat | ls <= o; ln <= o; o <= m] @{
    offset = int(o),
    line = int(ln),
    lineStart = int(ls)
}

(* The row index is a rejected row: it is logged and nothing is written. *)
fn row_rejected(row: int):<1> void =
    println!("event=search_results status=rejected reason=negative_row value=", row)

(* Result words are written into buffers grown to hold them (bufn_reserve proves
   the capacity in the type): the row is data, the word offsets follow from it,
   and no write carries a run-time index check. *)
fn append_jump{r:nat | r <= RESULT_ROWS}(
    jumps: &Buf >> _,
    row: int(r),
    file: int,
    line: int,
    column: int
):<1> void = let
    val () = buf_index_var(jumps)
    val () = bufn_reserve(jumps, WORD32_BYTES * (SEARCH_JUMP_WORDS * (row + 1)))
    val () = bufn_set32(jumps, SEARCH_JUMP_WORDS * row + SEARCH_JUMP_FILE, file)
    val () = bufn_set32(jumps, SEARCH_JUMP_WORDS * row + SEARCH_JUMP_LINE, line)
    val () = bufn_set32(jumps, SEARCH_JUMP_WORDS * row + SEARCH_JUMP_COLUMN, column)
    val () = bufn_set_len(jumps, WORD32_BYTES * (SEARCH_JUMP_WORDS * (row + 1)))
in
    buf_unindex_var(jumps)
end

(* The row's words, then the bytes [start, stop) of source behind the text. *)
fn append_row{c,s,f,r:nat | f <= c; r <= RESULT_ROWS}(
    source: !BufN(c),
    start: int(s),
    stop: int(f),
    match: int,
    length: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    row: int(r)
):<1> void = let
    val offset = buf_len(text)
    val () = buf_index_var(metadata)
    val () = bufn_reserve(metadata, WORD32_BYTES * (SEARCH_RESULT_WORDS * (row + 1)))
    val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * row + SEARCH_RESULT_MATCH, match)
    val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * row + SEARCH_RESULT_TEXT, offset)
    val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * row + SEARCH_RESULT_LENGTH, stop - start)
    val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * row + SEARCH_RESULT_MATCH_LENGTH, length)
    val () = bufn_set_len(metadata, WORD32_BYTES * (SEARCH_RESULT_WORDS * (row + 1)))
    val () = buf_unindex_var(metadata)
in
    if start < stop then
        buf_append_range(text, source, start, stop - start)
    else
        ()
end

fn set_header_count{r:nat | r <= RESULT_ROWS}(
    metadata: &Buf >> _,
    row: int(r),
    n: int
):<1> void = let
    val () = buf_index_var(metadata)
    val () = bufn_reserve(metadata, WORD32_BYTES * (SEARCH_RESULT_WORDS * (row + 1)))
    val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * row + SEARCH_RESULT_MATCH_LENGTH, n)
in
    buf_unindex_var(metadata)
end

(* A scan over the source: o + k <= m <= c, so every byte read is in range. *)
fun cursor{c,m:nat | m <= c; c <= SZ_MAX}{o,k,ln,ls:nat | o + k <= m; ls <= o; ln <= o} .<k>. (
    left: int(k),
    source: !BufN(c),
    o: int(o),
    line: int(ln),
    line_start: int(ls)
):<> ResultCursorOf(m) =
    if left = 0 then
        @{offset = o, line = line, lineStart = line_start}
    else if bufn_get(source, o) = CHAR_LF then
        cursor{c,m}(left - 1, source, o + 1, line + 1, o + 1)
    else
        cursor{c,m}(left - 1, source, o + 1, line, line_start)

(* The cursor moved forward to the stored offset at; an offset before the cursor or past the
   source (not one a collected range holds) leaves it where it is. *)
fn cursor_to{c,m:nat | m <= c; c <= SZ_MAX}(
    source: !BufN(c),
    limit: int(m),
    state: ResultCursorOf(m),
    at: I32
):<> ResultCursorOf(m) =
    if at < state.offset then
        state
    else if at > limit then
        state
    else
        cursor{c,m}(at - state.offset, source, state.offset, state.line, state.lineStart)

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

(* The snippet window around a match that ends at finish: it starts at most 80 bytes before the
   match and ends at most 240 bytes after it, both moved off the middle of a UTF-8 sequence. *)
fn snippet{c,m,f,r:nat | m <= c; c <= SZ_MAX; f <= m; r <= RESULT_ROWS}(
    indexed: !BufN(c),
    length: int(m),
    state: ResultCursorOf(m),
    finish: int(f),
    text: &Buf >> _,
    metadata: &Buf >> _,
    row: int(r)
):<1> void = let
    val start = aligned_run(UTF8_MAX_SEQUENCE_BYTES, indexed, lead_in(state.offset), state.offset)
    val raw_en = min_nat(length, finish + SEARCH_SNIPPET_AFTER_BYTES)
    val stop = aligned_run(
        UTF8_MAX_SEQUENCE_BYTES,
        indexed,
        raw_en,
        min_nat(length, raw_en + UTF8_MAX_SEQUENCE_BYTES)
    )
    val seen = min_nat(finish, stop)
in
    append_row(indexed, start, stop, state.offset - start, seen - state.offset, text, metadata, row)
end

(* A collected range is a match inside the source: 0 <= at <= finish <= m. The ranges buffer holds
   words 2i and 2i + 1 for i < n (8*n <= rc). The rows shown never pass RESULT_ROWS, and the
   emitted count is what this call added, so the rows after it are rw + emitted - e. *)
fun emit_ranges
    {c,m,rc,n,i,rw,e:nat |
        m <= c;
        c <= SZ_MAX;
        rc <= SZ_MAX;
        8 * n <= rc;
        i <= n;
        e <= i;
        rw <= RESULT_ROWS
    }
    .<n-i>.
(
    indexed: !BufN(c),
    length: int(m),
    ranges: !BufN(rc),
    n: int(n),
    i: int(i),
    file: int,
    state: ResultCursorOf(m),
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: int(rw),
    emitted: int(e)
):<1> [x:nat | e <= x; rw + x - e <= RESULT_ROWS] int(x) =
    if i >= n then
        emitted
    else if rows >= SEARCH_RESULT_LIMIT then
        emitted
    else let
        val at = bufn_get32(ranges, 2 * i + LITERAL_RANGE_START)
        val finish = bufn_get32(ranges, 2 * i + LITERAL_RANGE_FINISH)
    in
        if at < 0 then
            emitted
        else if finish < at then
            emitted
        else if finish > length then
            emitted
        else let
            val next = cursor_to(indexed, length, state, at)
            val () = snippet(indexed, length, next, finish, text, metadata, rows)
            val () = append_jump(jumps, rows, file, next.line, at - next.lineStart)
        in
            emit_ranges(
                indexed,
                length,
                ranges,
                n,
                i + 1,
                file,
                next,
                text,
                metadata,
                jumps,
                rows + 1,
                emitted + 1
            )
        end
    end

(* The ranges buffer holds at least count ranges (the collector reserved them);
   the emitted prefix is bounded by both. *)
fn emit_checked{c,m,rc,k,rw:nat | m <= c; c <= SZ_MAX; rc <= SZ_MAX; rw <= RESULT_ROWS}(
    indexed: !BufN(c),
    length: int(m),
    ranges: !BufN(rc),
    count: int(k),
    file: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: int(rw)
):<1> [x:nat | rw + x <= RESULT_ROWS] int(x) =
    emit_ranges(
        indexed,
        length,
        ranges,
        min_nat(count, bufn_capacity(ranges) / 8),
        0,
        file,
        @{offset = 0, line = 0, lineStart = 0},
        text,
        metadata,
        jumps,
        rows,
        0
    )

(* The file header row at r, then the rows of its matches: rows r + 1 .. r + 1 + n, and the
   header carries the count n. *)
fn append_collected
    {c,m,pc,rc,k,r:nat | m <= c; c <= SZ_MAX; pc <= SZ_MAX; rc <= SZ_MAX; r < RESULT_ROWS - 1}
(
    indexed: !BufN(c),
    length: int(m),
    path: !BufN(pc),
    ranges: !BufN(rc),
    count: int(k),
    file: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    row: int(r),
    rows: &int >> _
):<1> SearchAppendResult = let
    val () = append_row(path, 0, bufn_len(path), HEADER_MATCH, 0, text, metadata, row)
    val () = append_jump(jumps, row, file, 0, 0)
    val n = emit_checked(indexed, length, ranges, count, file, text, metadata, jumps, row + 1)
    val () = rows := row + 1 + n
    val () = set_header_count(metadata, row, n)
in
    @{matches = n, truncated = n < count}
end

(* A count of 0 is no match and a negative one a rejected search (a truncated result). The row
   the matches start at comes from the caller's counter: it is read once here (the one gate of
   the result rows), a negative counter is rejected and a counter near the limit is a
   truncated result. *)
fn append_rows{k:int | k >= 1}(
    source: !Buf,
    path: !Buf,
    count: int(k),
    file: int,
    ranges: &Buf >> _,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
):<1> SearchAppendResult = let
    val [r:int] row = airlock_int(rows)
in
    if row >= SEARCH_RESULT_LIMIT - 1 then
        @{matches = 0, truncated = true}
    else if row < 0 then let
        val () = row_rejected(row)
    in
        @{matches = 0, truncated = true}
    end else let
        val () = buf_index_borrow(source)
        val () = buf_index_borrow(path)
        val () = buf_index_var(ranges)
        val result = append_collected(
            source,
            bufn_len(source),
            path,
            ranges,
            count,
            file,
            text,
            metadata,
            jumps,
            row,
            rows
        )
        val () = buf_unindex_var(ranges)
        val () = buf_unindex_borrow(path)
        val () = buf_unindex_borrow(source)
    in
        result
    end
end

fn append_counted{k:int}(
    source: !Buf,
    path: !Buf,
    count: int(k),
    file: int,
    ranges: &Buf >> _,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
):<1> SearchAppendResult =
    if count <= 0 then
        @{matches = 0, truncated = count < 0}
    else
        append_rows(source, path, count, file, ranges, text, metadata, jumps, rows)

implement search_append_matches(source, path, pattern, file, text, metadata, jumps, rows) = let
    var ranges = buf_make(0)
    val count = literal_collect(pattern, source, ranges, SEARCH_RESULT_LIMIT + 1)
    val result = append_counted(source, path, count, file, ranges, text, metadata, jumps, rows)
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
    | ~FileMissing() => @{matches = 0, truncated = true}
    | ~FileRejected(e) => @{matches = 0, truncated = true}
