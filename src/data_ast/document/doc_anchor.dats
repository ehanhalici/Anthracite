#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_anchor.sats"

macdef ANCHOR_INDEX_HEADER_WORDS = 1
macdef ANCHOR_ENTRY_WORDS = 6
macdef ANCHOR_KIND = 0
macdef ANCHOR_LABEL_START = 1
macdef ANCHOR_LABEL_FINISH = 2
macdef ANCHOR_TARGET_START = 3
macdef ANCHOR_TARGET_FINISH = 4
macdef ANCHOR_MARKER = 5
macdef ANCHOR_BLOCK = 0
macdef ANCHOR_HEADING = 1

typedef AnchorEntry = @{
    kind = int,
    labelStart = int,
    labelFinish = int,
    target = AnchorTarget
}

typedef ParagraphRun = @{
    parent = int,
    start = int,
    finish = int,
    line = int
}

fun whitespace(byte: int): bool =
    ieq(byte, CHAR_SPACE)
        orelse ieq(byte, CHAR_TAB)
        orelse ieq(byte, CHAR_LF)
        orelse ieq(byte, CHAR_CR)

fun id_byte(byte: int): bool =
    (ige(byte, CHAR_LOWER_A) andalso ile(byte, CHAR_LOWER_Z))
        orelse (ige(byte, CHAR_UPPER_A) andalso ile(byte, CHAR_UPPER_Z))
        orelse (ige(byte, CHAR_ZERO) andalso ile(byte, CHAR_NINE))
        orelse ieq(byte, CHAR_MINUS)

(* Scan back from finish <= t while the byte before it is whitespace / an id
   byte: every byte read is below finish, so below t. Each step consumes one of
   the left steps; finish <= start leaves finish unchanged. *)
fun trim_end{n,t:nat}{f:nat | f <= t}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    start: int,
    finish: int(f)
): [r:nat | r <= f] int(r) =
    if finish <= start then
        finish
    else if left = 0 then
        finish
    else if finish = 0 then
        finish
    else if whitespace(doc_byte_at(d, finish - 1)) then
        trim_end(left - 1, d, start, finish - 1)
    else
        finish

fun label_start{n,t:nat}{f:nat | f <= t}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    start: int,
    finish: int(f)
): [r:nat | r <= f] int(r) =
    if finish <= start then
        finish
    else if left = 0 then
        finish
    else if finish = 0 then
        finish
    else if id_byte(doc_byte_at(d, finish - 1)) then
        label_start(left - 1, d, start, finish - 1)
    else
        finish

(* A caret at the label start that is the line start or follows whitespace. *)
fun marker_valid{n,t:nat}{s:int}{e,l:nat | l <= e; e <= t}(
    d: !DocOf(n, t),
    start: int(s),
    label: int(l),
    endpos: int(e)
): bool =
    if endpos > label then (
        if label >= 1 then let
            val marker = label - 1
        in
            if marker >= start then (
                if ieq(doc_byte_at(d, marker), CHAR_CARET) then (
                    if marker = start then
                        true
                    else if marker >= 1 then
                        whitespace(doc_byte_at(d, marker - 1))
                    else
                        false
                ) else
                    false
            ) else
                false
        end else
            false
    ) else
        false

(* start is a line start (a natural, doc_line_start). *)
fun line_marker{n,t:nat}{s:nat}(d: !DocOf(n, t), start: int(s), finish: int): @(int, int) = let
    val tl = doc_text_len(d)
in
    case+ text_ix(tl + 1, finish) of
    | @{found = false, at = _} => @(~1, finish)
    | @{found = true, at = f} => let
            val endpos = trim_end(f, d, start, f)
            val label = label_start(endpos, d, start, endpos)
            val valid = marker_valid(d, start, label, endpos)
        in
            @(if valid then label - 1 else ~1, endpos)
        end
end

fun block_rank(kind: NodeKind): int =
    if is_kind(kind, KLi) then
        3
    else if is_kind(kind, KPara) then
        2
    else if is_kind(kind, KQuote)
        orelse is_kind(kind, KCallout)
        orelse is_kind(kind, KTable)
        orelse is_kind(kind, KCode)
    then
        1
    else
        0

(* The owner stack holds node words; bufn_len is bounded by the capacity (a
   static index), so the words below the length are proven. *)
fun stack_top{c:nat}(stack: !BufN(c)): int = let
    val [l:int] l = bufn_len(stack)
in
    if l < 4 then ~1 else bufn_get32(stack, l / 4 - 1)
end

fun stack_top_open(stack: &Buf >> _): int = let
    val () = buf_index_var(stack)
    val v = stack_top(stack)
    val () = buf_unindex_var(stack)
in
    v
end

(* The stack length in bytes, as a natural number: read from the indexed view. *)
fun stack_len(stack: &Buf >> _): [l:nat] int(l) = let
    val () = buf_index_var(stack)
    val [l:int] l = bufn_len(stack)
    val () = buf_unindex_var(stack)
in
    l
end

fun stack_trim{n,t:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    nn: int(n),
    stack: &Buf >> _,
    point: int
): void =
    if left = 0 then
        ()
    else let
        val length = stack_len(stack)
    in
        if length < 4 then
            ()
        else let
            val node = stack_top_open(stack)
        in
            case+ node_ix(nn, node) of
            | @{found = false, at = _} => ()
            | @{found = true, at = i} =>
                if ile(doc_node_end_at(d, i), point) then let
                    val () = buf_truncate(stack, length - 4)
                in
                    stack_trim(left - 1, d, nn, stack, point)
                end else
                    ()
        end
    end

fun stack_push(stack: &Buf >> _, node: int): void = let
    val length = stack_len(stack)
    val () = buf_index_var(stack)
    val () = bufn_reserve(stack, length + 4)
    val () = bufn_set32(stack, length / 4, node)
    val () = bufn_set_len(stack, length + 4)
in
    buf_unindex_var(stack)
end

fun paragraph_extend{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    node: int(i),
    run: &ParagraphRun >> _
): void =
    if not(is_kind(doc_node_kind_at(d, node), KPara)) then
        ()
    else let
        val start = doc_node_start_at(d, node)
        val finish = doc_node_end_at(d, node)
        val parent = doc_node_parent_at(d, node)
        val line = doc_line_of(d, start)
        val connected = ieq(parent, run.parent) andalso ieq(line, iadd(run.line, 1))
    in
        run := @{
            parent = parent,
            start = if connected then run.start else start,
            finish = finish,
            line = doc_line_of(d, imax(start, isub(finish, 1)))
        }
    end

(* left = nodes not yet visited (nnodes - cursor); each step consumes one. *)
fun owner_advance{n,t:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(n, t),
    nn: int(n),
    stack: &Buf >> _,
    cursor: &int >> _,
    point: int,
    run: &ParagraphRun >> _
): void =
    if left = 0 then
        ()
    else (
        case+ node_ix(nn, cursor) of
        | @{found = false, at = _} => ()
        | @{found = true, at = node} =>
            if igt(doc_node_start_at(d, node), point) then
                ()
            else let
                val () = cursor := iadd(cursor, 1)
                val () = stack_trim(
                    stack_len(stack) / WORD32_BYTES,
                    d,
                    nn,
                    stack,
                    doc_node_start_at(d, node)
                )
                val () =
                    if igt(block_rank(doc_node_kind_at(d, node)), 0) then
                        stack_push(stack, node)
                    else
                        ()
                val () = paragraph_extend(d, node, run)
            in
                owner_advance(left - 1, d, nn, stack, cursor, point, run)
            end
    )

(* The nodes not yet visited are nn - cursor; a cursor at or past the table has
   none left. *)
fun owner_advance_from{n,t:nat}(
    d: !DocOf(n, t),
    nn: int(n),
    stack: &Buf >> _,
    cursor: &int >> _,
    point: int,
    run: &ParagraphRun >> _
): void = let
    val left = airlock_int(isub(nn, cursor))
in
    if left > 0 then
        owner_advance(left, d, nn, stack, cursor, point, run)
    else
        ()
end

(* Walk the n stack words: word i < n is proven (4*n <= c is checked once in
   owner_choose_open). A stored node that is not in the table is ~2 (no owner). *)
fun owner_choose{n,t:nat}{c,k:nat | 4 * k <= c}{i:nat | i <= k} .<k-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    stack: !BufN(c),
    count: int(k),
    marker: int,
    i: int(i),
    best: int,
    rank: int
): int =
    if i >= count then
        best
    else let
        val node = bufn_get32(stack, i)
    in
        case+ node_ix(nn, node) of
        | @{found = false, at = _} => ~2
        | @{found = true, at = ni} => let
                val kind = doc_node_kind_at(d, ni)
                val candidate = block_rank(kind)
            in
                if is_kind(kind, KCode) andalso ilt(marker, doc_node_end_at(d, ni)) then
                    ~2
                else
                    owner_choose(
                        d,
                        nn,
                        stack,
                        count,
                        marker,
                        i + 1,
                        if ige(candidate, rank) then node else best,
                        imax(rank, candidate)
                    )
            end
    end

fun owner_choose_open{n,t:nat}(
    d: !DocOf(n, t),
    nn: int(n),
    stack: &Buf >> _,
    marker: int
): int = let
    val () = buf_index_var(stack)
    val [l:int] l = bufn_len(stack)
    val node = owner_choose(d, nn, stack, l / 4, marker, 0, ~1, 0)
    val () = buf_unindex_var(stack)
in
    node
end

fun block_target{n,t:nat}(
    d: !DocOf(n, t),
    stack: &Buf >> _,
    cursor: &int >> _,
    start: int,
    marker: int,
    finish: int,
    run: &ParagraphRun >> _
): AnchorTarget = let
    val nn = doc_node_count(d)
    val tl = doc_text_len(d)
    val reject: AnchorTarget = @{found = false, start = start, finish = finish, marker = marker}
in
    case+ text_ix(tl + 1, marker) of
    | @{found = false, at = _} => reject
    | @{found = true, at = m} => (
            case+ text_ix(tl + 1, start) of
            | @{found = false, at = _} => reject
            | @{found = true, at = s} => let
                    val content = trim_end(m, d, start, m)
                    val point =
                        if igt(content, start) then
                            marker
                        else
                            isub(trim_end(s, d, 0, s), 1)
                    val () = owner_advance_from(d, nn, stack, cursor, point, run)
                    val () = stack_trim(stack_len(stack) / WORD32_BYTES, d, nn, stack, point)
                    val node = owner_choose_open(d, nn, stack, marker)
                    val fallback =
                        if ige(point, 0) then
                            doc_line_start(d, doc_line_of(d, point))
                        else
                            start
                in
                    if ilt(node, 0) then
                        @{found = ine(node, ~2), start = fallback, finish = finish, marker = marker}
                    else (
                        case+ node_ix(nn, node) of
                        | @{found = false, at = _} => @{
                                found = false,
                                start = fallback,
                                finish = finish,
                                marker = marker
                            }
                        | @{found = true, at = ni} => @{
                                found = true,
                                start =
                                    if is_kind(doc_node_kind_at(d, ni), KPara) then
                                        run.start
                                    else
                                        doc_node_start_at(d, ni),
                                finish = doc_node_end_at(d, ni),
                                marker = marker
                            }
                    )
                end
        )
end

(* Entry words at..at+5 (6 words = 24 bytes); capacity c holds them. *)
fun put_entry{c,a:nat | 4 * a + 24 <= c}(
    index: !BufN(c),
    at: int(a),
    entry: AnchorEntry
): void = let
    val () = bufn_set32(index, at + ANCHOR_KIND, entry.kind)
    val () = bufn_set32(index, at + ANCHOR_LABEL_START, entry.labelStart)
    val () = bufn_set32(index, at + ANCHOR_LABEL_FINISH, entry.labelFinish)
    val () = bufn_set32(index, at + ANCHOR_TARGET_START, entry.target.start)
    val () = bufn_set32(index, at + ANCHOR_TARGET_FINISH, entry.target.finish)
in
    bufn_set32(index, at + ANCHOR_MARKER, entry.target.marker)
end

fun append_entry(index: &Buf >> _, entry: AnchorEntry): void = let
    val () = buf_index_var(index)
    val [l:int] l = bufn_len(index)
    val at = l / WORD32_BYTES
    val () = bufn_reserve(index, 4 * at + 24)
    val () = put_entry(index, at, entry)
    val () = bufn_set_len(index, 4 * at + 24)
in
    buf_unindex_var(index)
end

fun block_entries{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    d: !DocOf(nD1, tD1),
    index: &Buf >> _,
    stack: &Buf >> _,
    cursor: &int >> _,
    line: int,
    run: &ParagraphRun >> _
): void =
    if left = 0 then
        ()
    else let
        val start = doc_line_start(d, line)
        val finish =
            if ilt(iadd(line, 1), doc_nlines(d)) then
                doc_line_start(d, iadd(line, 1))
            else
                doc_text_len(d)
        val (marker, labelFinish) = line_marker(d, start, finish)
        val () =
            if ige(marker, 0) then let
                val target = block_target(d, stack, cursor, start, marker, finish, run)
            in
                if target.found then
                    append_entry(
                        index,
                        @{
                            kind = ANCHOR_BLOCK,
                            labelStart = iadd(marker, 1),
                            labelFinish = labelFinish,
                            target = target
                        }
                    )
                else
                    ()
            end else
                ()
    in
        block_entries(left - 1, d, index, stack, cursor, iadd(line, 1), run)
    end

fun heading_entries{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    tl: int(t),
    index: &Buf >> _,
    i: int(i)
): void =
    if i >= nn then
        ()
    else let
        val () =
            if is_heading(doc_node_kind_at(d, i)) then let
                val start = doc_node_cstart_at(d, i)
            in
                case+ text_ix(tl + 1, doc_node_cend_at(d, i)) of
                | @{found = false, at = _} => ()
                | @{found = true, at = finish} => let
                        val target: AnchorTarget = @{
                            found = true,
                            start = doc_node_start_at(d, i),
                            finish = imax(doc_node_end_at(d, i), doc_node_fold_end_at(d, i)),
                            marker = doc_node_start_at(d, i)
                        }
                    in
                        append_entry(
                            index,
                            @{
                                kind = ANCHOR_HEADING,
                                labelStart = start,
                                labelFinish = trim_end(finish, d, start, finish),
                                target = target
                            }
                        )
                    end
            end else
                ()
    in
        heading_entries(d, nn, tl, index, i + 1)
    end

fun index_prepare{nD1,tD1:nat}(d: !DocOf(nD1, tD1), index: &Buf >> _): void =
    if igt(buf_len(index), 0) then
        ()
    else let
        val () = buf_extend(index, ANCHOR_INDEX_HEADER_WORDS * WORD32_BYTES)
        var stack = buf_make(0)
        var cursor: int = 0
        var run: ParagraphRun = @{parent = ~2, start = 0, finish = 0, line = ~2}
        val () = block_entries(doc_nlines(d), d, index, stack, cursor, 0, run)
        val () = buf_free(stack)
    in
        heading_entries(d, doc_node_count(d), doc_text_len(d), index, 0)
    end

(* The label occupies l bytes of the anchor text at offset o (o + l <= its length m);
   the document bytes s..s+l-1 are below its length t. *)
fun label_equal{n,t:nat}{a,o,l,s:nat | o + l <= a; s + l <= t} .<l>. (
    left: int(l),
    d: !DocOf(n, t),
    anchor: !BufN(a),
    source: int(s),
    query: int(o)
): bool =
    if left = 0 then
        true
    else
        ieq(doc_byte_at(d, source), bufn_get(anchor, query))
            andalso label_equal(left - 1, d, anchor, source + 1, query + 1)

(* Entry e of count: words 1+6e..6+6e (header word first); 4*(1+6*count) <= c is
   checked once in index_find_open, so every entry word is proven. *)
fun entry_word{c,n:nat | 4 * (1 + 6 * n) <= c}{e:nat | e < n}{f:nat | f < 6}(
    index: !BufN(c),
    count: int(n),
    e: int(e),
    field: int(f)
): int = bufn_get32(index, 1 + 6 * e + field)

fun label_matches{n,t:nat}{a,m,o:nat | m <= a; o <= m}(
    d: !DocOf(n, t),
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    start: int,
    finish: int
): bool = let
    val tl = doc_text_len(d)
in
    case+ text_ix(tl + 1, finish) of
    | @{found = false, at = _} => false
    | @{found = true, at = f} => let
            val [s:int] s = airlock_int(start)
        in
            if s >= 0 then (
                if s <= f then (let
                    val l = f - s
                in
                    if l = m - offset then
                        label_equal(l, d, anchor, s, offset)
                    else
                        false
                end) else
                    false
            ) else
                false
        end
end

fun index_find
    {nD1,tD1:nat}
    {c,n,a,m,o:nat | 4 * (1 + 6 * n) <= c; m <= a; o <= m}
    {e:nat | e <= n}
    .<n-e>.
(
    d: !DocOf(nD1, tD1),
    index: !BufN(c),
    count: int(n),
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    kind: int,
    e: int(e)
): AnchorTarget =
    if e >= count then
        @{found = false, start = 0, finish = 0, marker = 0}
    else let
        val start = entry_word(index, count, e, ANCHOR_LABEL_START)
        val finish = entry_word(index, count, e, ANCHOR_LABEL_FINISH)
        val matches =
            ieq(entry_word(index, count, e, ANCHOR_KIND), kind)
                andalso label_matches(d, anchor, m, offset, start, finish)
    in
        if matches then
            @{
                found = true,
                start = entry_word(index, count, e, ANCHOR_TARGET_START),
                finish = entry_word(index, count, e, ANCHOR_TARGET_FINISH),
                marker = entry_word(index, count, e, ANCHOR_MARKER)
            }
        else
            index_find(d, index, count, anchor, m, offset, kind, e + 1)
    end

(* The entries behind the header word of an index of w words (none when the
   header is absent). *)
fun index_entries{w:nat}(w: int(w)): [c:nat] int(c) =
    if w >= 1 then (w - 1) / ANCHOR_ENTRY_WORDS else 0

fun index_find_open{nD1,tD1:nat}{a,m,o:nat | m <= a; o <= m}(
    d: !DocOf(nD1, tD1),
    index: &Buf >> _,
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    kind: int
): AnchorTarget = let
    val () = buf_index_var(index)
    val [l:int] l = bufn_len(index)
    val count = index_entries(l / WORD32_BYTES)
    val () = bufn_reserve(index, 4 * (1 + 6 * count))
    val target = index_find(d, index, count, anchor, m, offset, kind, 0)
    val () = buf_unindex_var(index)
in
    target
end

(* The borrowed anchor text is read through an owned copy that is indexed once. *)
fun anchor_copy(anchor: !Buf): Buf = let
    val n = buf_len(anchor)
    var c: Buf = buf_make(iadd(n, 1))
    val () = buf_append_at(c, anchor, 0, n)
in
    c
end

fun find_with{nD1,tD1:nat}{a,m,o:nat | m <= a; o <= m}(
    d: !DocOf(nD1, tD1),
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    kind: int
): AnchorTarget = let
    var index = doc_anchor_index_take(d)
    val () = index_prepare(d, index)
    val target = index_find_open(d, index, anchor, m, offset, kind)
    val () = doc_anchor_index_put(d, index)
in
    target
end

fun resolve_nonempty{nD1,tD1:nat}{a,m:pos | m <= a}(
    d: !DocOf(nD1, tD1),
    anchor: !BufN(a),
    m: int(m)
): AnchorTarget =
    if ieq(bufn_get(anchor, 0), CHAR_CARET) then
        find_with(d, anchor, m, 1, ANCHOR_BLOCK)
    else
        find_with(d, anchor, m, 0, ANCHOR_HEADING)

fun resolve_text{nD1,tD1:nat}{a,m:nat | m <= a}(
    d: !DocOf(nD1, tD1),
    anchor: !BufN(a),
    m: int(m)
): AnchorTarget =
    if m > 0 then
        resolve_nonempty(d, anchor, m)
    else
        @{found = true, start = 0, finish = doc_text_len(d), marker = 0}

fun resolve_owned{nD1,tD1:nat}(d: !DocOf(nD1, tD1), text: Buf): AnchorTarget = let
    val copy = buf_index_open(text)
    val target = resolve_text(d, copy, bufn_len(copy))
    val () = bufn_free(copy)
in
    target
end

implement doc_resolve_anchor(d, anchor) = resolve_owned(d, anchor_copy(anchor))
