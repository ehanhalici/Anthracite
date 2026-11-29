#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/utf8_encoding.hats"
staload "mem.sats"
staload "airlock.sats"
staload "search/results/search_results.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_file_cache.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/common/ui_common.sats"

macdef SEARCH_SNIPPET_BEFORE_BYTES = 80
macdef SEARCH_SNIPPET_AFTER_BYTES = 240
macdef SEARCH_VFS_PATH_CAPACITY_BYTES = 512

typedef ResultCursor = @{
    offset = int,
    line = int,
    lineStart = int
}

(* Result words are written into buffers grown to hold them (bufn_reserve proves
   the capacity in the type): the row is data, the word offsets follow from it,
   and no write carries a run-time index check. *)
fun row_rejected(row: int): void =
    println!("event=search_results status=rejected reason=negative_row value=", row)

fun append_jump(jumps: &Buf >> _, row: int, file: int, line: int, column: int): void = let
    val r = airlock_int(row)
in
    if r < 0 then
        row_rejected(r)
    else let
        val () = buf_index_var(jumps)
        val () = bufn_reserve(jumps, WORD32_BYTES * (SEARCH_JUMP_WORDS * (r + 1)))
        val () = bufn_set32(jumps, SEARCH_JUMP_WORDS * r + SEARCH_JUMP_FILE, file)
        val () = bufn_set32(jumps, SEARCH_JUMP_WORDS * r + SEARCH_JUMP_LINE, line)
        val () = bufn_set32(jumps, SEARCH_JUMP_WORDS * r + SEARCH_JUMP_COLUMN, column)
        val () = bufn_set_len(jumps, WORD32_BYTES * (SEARCH_JUMP_WORDS * (r + 1)))
    in
        buf_unindex_var(jumps)
    end
end

fun append_row(
    source: !Buf,
    start: int,
    finish: int,
    match: int,
    length: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    row: int
): void = let
    val r = airlock_int(row)
in
    if r < 0 then
        row_rejected(r)
    else let
        val offset = buf_len(text)
        val () = buf_index_var(metadata)
        val () = bufn_reserve(metadata, WORD32_BYTES * (SEARCH_RESULT_WORDS * (r + 1)))
        val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * r + SEARCH_RESULT_MATCH, match)
        val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * r + SEARCH_RESULT_TEXT, offset)
        val () = bufn_set32(
            metadata,
            SEARCH_RESULT_WORDS * r + SEARCH_RESULT_LENGTH,
            isub(finish, start)
        )
        val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * r + SEARCH_RESULT_MATCH_LENGTH, length)
        val () = bufn_set_len(metadata, WORD32_BYTES * (SEARCH_RESULT_WORDS * (r + 1)))
        val () = buf_unindex_var(metadata)
    in
        buffer_append_range(text, source, start, finish)
    end
end

fun set_header_count(metadata: &Buf >> _, row: int, n: int): void = let
    val r = airlock_int(row)
in
    if r < 0 then
        row_rejected(r)
    else let
        val () = buf_index_var(metadata)
        val () = bufn_reserve(metadata, WORD32_BYTES * (SEARCH_RESULT_WORDS * (r + 1)))
        val () = bufn_set32(metadata, SEARCH_RESULT_WORDS * r + SEARCH_RESULT_MATCH_LENGTH, n)
    in
        buf_unindex_var(metadata)
    end
end

(* A scan over the source copy: o + k <= c, so every byte read is in range. *)
fun cursor{c,o,k:nat | o + k <= c} .<k>. (
    left: int(k),
    source: !BufN(c),
    o: int(o),
    line: int,
    line_start: int
): ResultCursor =
    if left = 0 then
        @{offset = o, line = line, lineStart = line_start}
    else let
        val newline = ieq(bufn_get(source, o), CHAR_LF)
    in
        cursor(
            left - 1,
            source,
            o + 1,
            iadd(line, if newline then 1 else 0),
            if newline then o + 1 else line_start
        )
    end

fun cursor_to{c:nat}(source: !BufN(c), state: ResultCursor, at: int): ResultCursor = let
    val o = airlock_int(state.offset)
    val a = airlock_int(at)
in
    if o >= 0 then (
        if o <= a then (
            if a <= bufn_capacity(source) then
                cursor(a - o, source, o, state.line, state.lineStart)
            else
                state
        ) else
            state
    ) else
        state
end

fun aligned_run{c,at,limit,k:nat | limit <= c} .<k>. (
    left: int(k),
    source: !BufN(c),
    at: int(at),
    limit: int(limit)
): int =
    if left = 0 then
        at
    else if at >= limit then
        at
    else let
        val byte = bufn_get(source, at)
    in
        if ige(byte, 128) andalso ile(byte, 191) then
            aligned_run(left - 1, source, at + 1, limit)
        else
            at
    end

fun aligned{c,k:nat}(left: int(k), source: !BufN(c), at: int, limit: int): int = let
    val a = airlock_int(at)
    val l = airlock_int(limit)
in
    if a >= 0 then (
        if l >= 0 then (
            if l <= bufn_capacity(source) then
                aligned_run(left, source, a, l)
            else
                at
        ) else
            at
    ) else
        at
end

fun snippet{c:nat}(
    source: !Buf,
    indexed: !BufN(c),
    state: ResultCursor,
    finish: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    row: int
): void = let
    val length = buf_len(source)
    (* clamp: the snippet window starts at byte 0 when the match is nearer the start than the lead-in *)
    val raw_st = imax(0, isub(state.offset, SEARCH_SNIPPET_BEFORE_BYTES))
    val raw_en = imin(length, iadd(finish, SEARCH_SNIPPET_AFTER_BYTES))
    val start = aligned(UTF8_MAX_SEQUENCE_BYTES, indexed, raw_st, state.offset)
    val stop = aligned(
        UTF8_MAX_SEQUENCE_BYTES,
        indexed,
        raw_en,
        imin(length, iadd(raw_en, UTF8_MAX_SEQUENCE_BYTES))
    )
in
    append_row(
        source,
        start,
        stop,
        isub(state.offset, start),
        isub(imin(finish, stop), state.offset),
        text,
        metadata,
        row
    )
end

(* Range i < n holds words 2i and 2i + 1; 8*n <= r follows from the caller's bound. *)
fun emit_ranges{c,r,n,i:nat | 8 * n <= r; i <= n} .<n-i>. (
    source: !Buf,
    indexed: !BufN(c),
    ranges: !BufN(r),
    n: int(n),
    i: int(i),
    file: int,
    state: ResultCursor,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _,
    emitted: int
): int =
    if i >= n then
        emitted
    else if ige(rows, SEARCH_RESULT_LIMIT) then
        emitted
    else let
        val at = bufn_get32(ranges, 2 * i + LITERAL_RANGE_START)
        val finish = bufn_get32(ranges, 2 * i + LITERAL_RANGE_FINISH)
        val next = cursor_to(indexed, state, at)
        val () = snippet(source, indexed, next, finish, text, metadata, rows)
        val () = append_jump(jumps, rows, file, next.line, isub(at, next.lineStart))
        val () = rows := iadd(rows, 1)
    in
        emit_ranges(
            source,
            indexed,
            ranges,
            n,
            i + 1,
            file,
            next,
            text,
            metadata,
            jumps,
            rows,
            iadd(emitted, 1)
        )
    end

fun min_nat{a,b:nat}(a: int(a), b: int(b)): [c:nat | c <= a; c <= b] int(c) = if a < b then a else b

(* The ranges buffer holds at least count ranges (the collector reserved them);
   the emitted prefix is bounded by both. *)
fun emit_checked{c,r,k:nat}(
    source: !Buf,
    indexed: !BufN(c),
    ranges: !BufN(r),
    count: int(k),
    file: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): int =
    emit_ranges(
        source,
        indexed,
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

fun append_collected{c,r:nat}(
    source: !Buf,
    indexed: !BufN(c),
    path: !Buf,
    ranges: !BufN(r),
    count: int,
    file: int,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): SearchAppendResult = let
    val c = airlock_int(count)
in
    if c <= 0 then
        @{matches = 0, truncated = (c < 0)}
    else if ige(rows, isub(SEARCH_RESULT_LIMIT, 1)) then
        @{matches = 0, truncated = true}
    else let
        val header_row = rows
        val () =
            append_row(path, 0, buf_len(path), SEARCH_RESULT_FILE_HEADER, 0, text, metadata, rows)
        val () = append_jump(jumps, rows, file, 0, 0)
        val () = rows := iadd(rows, 1)
        val n = emit_checked(source, indexed, ranges, c, file, text, metadata, jumps, rows)
        val () = set_header_count(metadata, header_row, n)
    in
        @{matches = n, truncated = ilt(n, c)}
    end
end

fun append_indexed(
    source: !Buf,
    path: !Buf,
    count: int,
    file: int,
    ranges: &Buf >> _,
    text: &Buf >> _,
    metadata: &Buf >> _,
    jumps: &Buf >> _,
    rows: &int >> _
): SearchAppendResult = let
    val length = buf_len(source)
    var copy = buf_make(length)
    val () = buf_append_at(copy, source, 0, length)
    val () = buf_index_var(copy)
    val () = buf_index_var(ranges)
    val result =
        append_collected(source, copy, path, ranges, count, file, text, metadata, jumps, rows)
    val () = buf_unindex_var(ranges)
    val () = buf_unindex_var(copy)
    val () = buf_free(copy)
in
    result
end

implement search_append_matches(source, path, pattern, file, text, metadata, jumps, rows) = let
    var ranges = buf_make(0)
    val count = literal_collect(pattern, source, ranges, iadd(SEARCH_RESULT_LIMIT, 1))
    val result = append_indexed(source, path, count, file, ranges, text, metadata, jumps, rows)
    val () = buf_free(ranges)
in
    result
end

implement search_tab_text(path, tabs) = let
    var text = buf_make(0)
    val found = tabs_copy_doc_text(tabs, path, text)
in
    if igt(found, 0) then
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
