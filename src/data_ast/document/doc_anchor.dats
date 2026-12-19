#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/ascii_scan.hats"
#include "data_ast/span_last_byte.hats"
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

(* The span and marker an entry stores (a found target). *)
typedef AnchorSpan = @{
    start = int,
    finish = int,
    marker = int
}

typedef AnchorEntry = @{
    kind = int,
    labelStart = int,
    labelFinish = int,
    target = AnchorSpan
}

(* The line of the last paragraph seen, or ~2 before the first. *)
typedef RunLine = [l:int | ~2 <= l; l < DOC_LINE_MAX] int(l)

typedef ParagraphRun = @{
    parent = int,
    start = int,
    finish = int,
    line = RunLine
}

(* Scan back from finish <= t while the byte before it is whitespace / an id
   byte: every byte read is below finish, so below t, and finish itself is the measure;
   finish <= start leaves finish unchanged. *)
fun trim_end{n,t:nat}{f:nat | f <= t} .<f>. (
    d: !DocOf(n, t),
    start: int,
    finish: int(f)
):<1> [r:nat | r <= f] int(r) =
    if finish <= start then
        finish
    else if finish = 0 then
        finish
    else let
        val f1 = arith_sub(finish, 1)
    in
        if is_text_blank(doc_byte_at(d, f1)) then
            trim_end(d, start, f1)
        else
            finish
    end

fun label_start{n,t:nat}{f:nat | f <= t} .<f>. (
    d: !DocOf(n, t),
    start: int,
    finish: int(f)
):<1> [r:nat | r <= f] int(r) =
    if finish <= start then
        finish
    else if finish = 0 then
        finish
    else let
        val f1 = arith_sub(finish, 1)
    in
        if is_block_id_byte(doc_byte_at(d, f1)) then
            label_start(d, start, f1)
        else
            finish
    end

(* A caret at the label start that is the line start or follows whitespace. *)
fn marker_valid{n,t:nat}{s:int}{e,l:nat | l <= e; e <= t}(
    d: !DocOf(n, t),
    start: int(s),
    label: int(l),
    endpos: int(e)
):<1> bool =
    if endpos <= label then
        false
    else if label < 1 then
        false
    else let
        val marker = label - 1
    in
        if marker < start then
            false
        else if not(ieq(doc_byte_at(d, marker), CHAR_CARET)) then
            false
        else if marker = start then
            true
        else if marker < 1 then
            false
        else
            is_text_blank(doc_byte_at(d, marker - 1))
    end

(* start is a line start (a natural, doc_line_start). *)
fn line_marker{n,t:nat}{s:nat}(
    d: !DocOf(n, t),
    start: int(s),
    finish: int
):<1> @([m:int | ~1 <= m; m <= t] int(m), int) = let
    val tl = doc_text_len(d)
in
    case+ text_ix(tl + 1, finish) of
    | @{found = false, at = _} => @(~1, finish)
    | @{found = true, at = f} => let
            val endpos = trim_end(d, start, f)
            val label = label_start(d, start, endpos)
            val valid = marker_valid(d, start, label, endpos)
        in
            @(if valid then label - 1 else ~1, endpos)
        end
end

fn block_rank(kind: NodeKind):<1> int =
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
   static index), so the words below the length are proven. The top word is read as a node of
   the table; an empty stack has no top node. *)
fn stack_top{n:nat}{c:nat}(nn: int(n), stack: !BufN(c)):<> NodeIxRead(n) = let
    val [l:int] l = bufn_len(stack)
in
    if l < 4 then
        @{found = false, at = 0}
    else
        node_ix(nn, bufn_get32(stack, l / 4 - 1))
end

fn stack_top_open{n:nat}(nn: int(n), stack: &Buf >> _):<> NodeIxRead(n) = let
    val () = buf_index_var(stack)
    val v = stack_top(nn, stack)
    val () = buf_unindex_var(stack)
in
    v
end

(* The stack length in bytes, a size: read from the indexed view. *)
fn stack_len(stack: &Buf >> _):<> Sz = let
    val () = buf_index_var(stack)
    val [l:int] l = bufn_len(stack)
    val () = buf_unindex_var(stack)
in
    l
end

(* Pop the owners that end at or before point: length is the stack length in bytes, and every pop
   shortens it by one word, so it is the measure. *)
fun stack_trim{n,t:nat}{l:nat} .<l>. (
    d: !DocOf(n, t),
    nn: int(n),
    stack: &Buf >> _,
    point: int,
    length: int(l)
):<1> void =
    if length < 4 then
        ()
    else
        case+ stack_top_open(nn, stack) of
        | @{found = false, at = _} => ()
        | @{found = true, at = i} =>
            if ile(doc_node_end_at(d, i), point) then let
                val rest = arith_sub(length, 4)
                val () = buf_truncate(stack, rest)
            in
                stack_trim(d, nn, stack, point, rest)
            end else
                ()

fn stack_push(stack: &Buf >> _, node: int):<1> void = let
    val length = stack_len(stack)
    val () = buf_index_var(stack)
    val () = bufn_reserve(stack, length + 4)
    val () = bufn_set32(stack, length / 4, node)
    val () = bufn_set_len(stack, length + 4)
in
    buf_unindex_var(stack)
end

fn paragraph_extend{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    node: int(i),
    run: &ParagraphRun >> _
):<1> void =
    if not(is_kind(doc_node_kind_at(d, node), KPara)) then
        ()
    else let
        val start = doc_node_start_at(d, node)
        val finish = doc_node_end_at(d, node)
        val parent = doc_node_parent_at(d, node)
        val line = doc_line_of(d, start)
        val connected = ieq(parent, run.parent) andalso ieq(line, arith_add(run.line, 1))
    in
        run := @{
            parent = parent,
            start = if connected then run.start else start,
            finish = finish,
            line = doc_line_of(d, span_last_byte(start, finish))
        }
    end

(* The node cursor c < n walks the table: the nodes not yet visited (n - c) are the measure. The
   result is the first node not consumed (n when every node was). *)
fun owner_advance{n,t:nat}{c:nat | c < n} .<n-c>. (
    d: !DocOf(n, t),
    nn: int(n),
    stack: &Buf >> _,
    c: int(c),
    point: int,
    run: &ParagraphRun >> _
):<1> [r:nat | r <= n] int(r) = let
    prval () = doc_bounds(d)
    val st = doc_node_start_at(d, c)
in
    if igt(st, point) then
        c
    else let
        val length = stack_len(stack)
        val () = stack_trim(d, nn, stack, st, length)
        val () =
            if igt(block_rank(doc_node_kind_at(d, c)), 0) then
                stack_push(stack, c)
            else
                ()
        val () = paragraph_extend(d, c, run)
        val c1 = arith_add(c, 1)
    in
        if c1 < nn then
            owner_advance(d, nn, stack, c1, point, run)
        else
            c1
    end
end

(* A cursor outside the table has no node left to visit. *)
fn owner_advance_from{n,t:nat}(
    d: !DocOf(n, t),
    nn: int(n),
    stack: &Buf >> _,
    cursor: &int >> _,
    point: int,
    run: &ParagraphRun >> _
):<1> void =
    case+ node_ix(nn, cursor) of
    | @{found = false, at = _} => ()
    | @{found = true, at = c} => cursor := owner_advance(d, nn, stack, c, point, run)

(* Walk the n stack words: word i < n is proven (4*n <= c is checked once in
   owner_choose_open). A stored node that is not in the table is ~2 (no owner). *)
fun owner_choose{n,t:nat}{c,k:nat | 4 * k <= c; c <= SZ_MAX}{i:nat | i <= k} .<k-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    stack: !BufN(c),
    count: int(k),
    marker: int,
    i: int(i),
    best: int,
    rank: int
):<1> int =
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
                        max(rank, candidate)
                    )
            end
    end

fn owner_choose_open{n,t:nat}(
    d: !DocOf(n, t),
    nn: int(n),
    stack: &Buf >> _,
    marker: int
):<1> int = let
    val () = buf_index_var(stack)
    val [l:int] l = bufn_len(stack)
    val node = owner_choose(d, nn, stack, l / 4, marker, 0, ~1, 0)
    val () = buf_unindex_var(stack)
in
    node
end

(* Entry words at..at+5 (6 words = 24 bytes); capacity c holds them. *)
fn put_entry{c,a:nat | 4 * a + 24 <= c; c <= SZ_MAX}(
    index: !BufN(c),
    at: int(a),
    entry: AnchorEntry
):<!wrt> void = let
    val () = bufn_set32(index, at + ANCHOR_KIND, entry.kind)
    val () = bufn_set32(index, at + ANCHOR_LABEL_START, entry.labelStart)
    val () = bufn_set32(index, at + ANCHOR_LABEL_FINISH, entry.labelFinish)
    val () = bufn_set32(index, at + ANCHOR_TARGET_START, entry.target.start)
    val () = bufn_set32(index, at + ANCHOR_TARGET_FINISH, entry.target.finish)
in
    bufn_set32(index, at + ANCHOR_MARKER, entry.target.marker)
end

fn append_entry(index: &Buf >> _, entry: AnchorEntry):<1> void = let
    val () = buf_index_var(index)
    val [l:int] l = bufn_len(index)
    val at = l / WORD32_BYTES
    val () = bufn_reserve(index, 4 * at + 24)
    val () = put_entry(index, at, entry)
    val () = bufn_set_len(index, 4 * at + 24)
in
    buf_unindex_var(index)
end

fn block_append(index: &Buf >> _, labelStart: int, labelFinish: int, span: AnchorSpan):<1> void =
    append_entry(
        index,
        @{kind = ANCHOR_BLOCK, labelStart = labelStart, labelFinish = labelFinish, target = span}
    )

(* The block ID entry of the marker line [start, finish): appended when the line has an owner. *)
fn block_entry_append{n,t:nat}(
    d: !DocOf(n, t),
    index: &Buf >> _,
    stack: &Buf >> _,
    cursor: &int >> _,
    start: int,
    marker: int,
    finish: int,
    labelStart: int,
    labelFinish: int,
    run: &ParagraphRun >> _
):<1> void = let
    val nn = doc_node_count(d)
    val tl = doc_text_len(d)
in
    case+ text_ix(tl + 1, marker) of
    | @{found = false, at = _} => ()
    | @{found = true, at = m} =>
        case+ text_ix(tl + 1, start) of
        | @{found = false, at = _} => ()
        | @{found = true, at = s} => let
                val content = trim_end(d, start, m)
                val point =
                    if igt(content, start) then
                        marker
                    else
                        arith_sub(trim_end(d, 0, s), 1)
                val () = owner_advance_from(d, nn, stack, cursor, point, run)
                val length = stack_len(stack)
                val () = stack_trim(d, nn, stack, point, length)
                val node = owner_choose_open(d, nn, stack, marker)
                val fallback =
                    if ige(point, 0) then
                        doc_line_start(d, doc_line_of(d, point))
                    else
                        start
            in
                if ilt(node, 0) then
                    if ine(node, ~2) then
                        block_append(
                            index,
                            labelStart,
                            labelFinish,
                            @{start = fallback, finish = finish, marker = marker}
                        )
                    else
                        ()
                else
                    case+ node_ix(nn, node) of
                    | @{found = false, at = _} => ()
                    | @{found = true, at = ni} => block_append(
                            index,
                            labelStart,
                            labelFinish,
                            @{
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
end

(* The lines [line, n) of n <= DOC_LINE_MAX: the lines left are the measure. *)
fun block_entries{nD1,tD1:nat}{l,nl:nat | l <= nl; nl <= DOC_LINE_MAX} .<nl-l>. (
    d: !DocOf(nD1, tD1),
    index: &Buf >> _,
    stack: &Buf >> _,
    cursor: &int >> _,
    line: int(l),
    n: int(nl),
    run: &ParagraphRun >> _
):<1> void =
    if line >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val next = arith_add(line, 1)
        val start = doc_line_start(d, line)
        val finish =
            if next < n then
                doc_line_start(d, next)
            else
                doc_text_len(d)
        val (marker, labelFinish) = line_marker(d, start, finish)
        val () =
            if ilt(marker, 0) then
                ()
            else
                block_entry_append(
                    d,
                    index,
                    stack,
                    cursor,
                    start,
                    marker,
                    finish,
                    arith_add(marker, 1),
                    labelFinish,
                    run
                )
    in
        block_entries(d, index, stack, cursor, next, n, run)
    end

fun heading_entries{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    tl: int(t),
    index: &Buf >> _,
    i: int(i)
):<1> void =
    if i >= nn then
        ()
    else let
        prval () = doc_bounds(d)
        val () =
            if is_heading(doc_node_kind_at(d, i)) then let
                val start = doc_node_cstart_at(d, i)
            in
                case+ text_ix(tl + 1, doc_node_cend_at(d, i)) of
                | @{found = false, at = _} => ()
                | @{found = true, at = finish} => let
                        val target: AnchorSpan = @{
                            start = doc_node_start_at(d, i),
                            finish = max(doc_node_end_at(d, i), doc_node_fold_end_at(d, i)),
                            marker = doc_node_start_at(d, i)
                        }
                    in
                        append_entry(
                            index,
                            @{
                                kind = ANCHOR_HEADING,
                                labelStart = start,
                                labelFinish = trim_end(d, start, finish),
                                target = target
                            }
                        )
                    end
            end else
                ()
    in
        heading_entries(d, nn, tl, index, i + 1)
    end

fn index_prepare{nD1,tD1:nat}(d: !DocOf(nD1, tD1), index: &Buf >> _):<1> void =
    if igt(buf_len(index), 0) then
        ()
    else let
        val () = buf_extend(index, ANCHOR_INDEX_HEADER_WORDS * WORD32_BYTES)
        var stack = buf_make(0)
        var cursor: int = 0
        var run: ParagraphRun = @{parent = ~2, start = 0, finish = 0, line = ~2}
        val () = block_entries(d, index, stack, cursor, 0, doc_nlines(d), run)
        val () = buf_free(stack)
    in
        heading_entries(d, doc_node_count(d), doc_text_len(d), index, 0)
    end

(* The label occupies l bytes of the anchor text at offset o (o + l <= its length m);
   the document bytes s..s+l-1 are below its length t. *)
fun label_equal{n,t:nat}{a,o,l,s:nat | o + l <= a; s + l <= t; a <= SZ_MAX} .<l>. (
    left: int(l),
    d: !DocOf(n, t),
    anchor: !BufN(a),
    source: int(s),
    query: int(o)
):<1> bool =
    if left = 0 then
        true
    else let
        prval () = doc_bounds(d)
    in
        ieq(doc_byte_at(d, source), bufn_get(anchor, query))
            andalso label_equal(left - 1, d, anchor, source + 1, query + 1)
    end

(* Entry e of count: words 1+6e..6+6e (header word first); 4*(1+6*count) <= c is
   checked once in index_find_open, so every entry word is proven. *)
fn entry_word{c,n:nat | 4 * (1 + 6 * n) <= c; c <= SZ_MAX}{e:nat | e < n}{f:nat | f < 6}(
    index: !BufN(c),
    count: int(n),
    e: int(e),
    field: int(f)
):<> I32 = bufn_get32(index, 1 + 6 * e + field)

fn label_matches{n,t:nat}{a,m,o:nat | m <= a; o <= m; a <= SZ_MAX}(
    d: !DocOf(n, t),
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    start: int,
    finish: int
):<1> bool = let
    val tl = doc_text_len(d)
in
    case+ text_ix(tl + 1, finish) of
    | @{found = false, at = _} => false
    | @{found = true, at = f} =>
        case+ text_ix(tl + 1, start) of
        | @{found = false, at = _} => false
        | @{found = true, at = s} =>
            if s > f then
                false
            else let
                val l = f - s
            in
                if l = m - offset then
                    label_equal(l, d, anchor, s, offset)
                else
                    false
            end
end

fun index_find
    {nD1,tD1:nat}
    {c,n,a,m,o:nat | 4 * (1 + 6 * n) <= c; c <= SZ_MAX; m <= a; o <= m; a <= SZ_MAX}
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
):<1> AnchorTarget =
    if e >= count then
        @{found = false, start = 0, finish = 0, marker = 0}
    else let
        val start = entry_word(index, count, e, ANCHOR_LABEL_START)
        val finish = entry_word(index, count, e, ANCHOR_LABEL_FINISH)
        val matches =
            ieq(entry_word(index, count, e, ANCHOR_KIND), kind)
                andalso label_matches(d, anchor, m, offset, start, finish)
    in
        if matches then let
            val [s:int] start = entry_word(index, count, e, ANCHOR_TARGET_START)
            val [f:int] finish = entry_word(index, count, e, ANCHOR_TARGET_FINISH)
            val [k:int] marker = entry_word(index, count, e, ANCHOR_MARKER)
        in
            @{found = true, start = start, finish = finish, marker = marker}
        end else
            index_find(d, index, count, anchor, m, offset, kind, e + 1)
    end

(* The entries behind the header word of an index of w words (none when the
   header is absent). *)
fn index_entries{w:nat}(w: int(w)):<> [c:nat | 6 * c < w || c == 0] int(c) =
    if w >= 1 then let
        prval [q:int,r:int] pdm = divmod_istot{w - 1,6}()
        prval () = divmod_mul_elim(pdm)
        prval pq = divmod_elim(pdm)
        prval () = mul_elim(pq)
    in
        arith_ndiv(w - 1, ANCHOR_ENTRY_WORDS)
    end else
        0

(* The whole words of a length of l bytes. *)
fn index_words{l:nat}(l: int(l)):<> [w:nat | 4 * w <= l] int(w) = let
    prval [q:int,r:int] pdm = divmod_istot{l,4}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval () = mul_elim(pq)
in
    arith_ndiv(l, WORD32_BYTES)
end

fn index_find_open{nD1,tD1:nat}{a,m,o:nat | m <= a; o <= m; a <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    index: &Buf >> _,
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    kind: int
):<1> AnchorTarget = let
    val () = buf_index_var(index)
    val [l:int] l = bufn_len(index)
    val count = index_entries(index_words(l))
    val () = bufn_reserve(index, 4 * (1 + 6 * count))
    val target = index_find(d, index, count, anchor, m, offset, kind, 0)
    val () = buf_unindex_var(index)
in
    target
end

(* The borrowed anchor text is read through an owned copy that is indexed once. *)
fn anchor_copy(anchor: !Buf):<1> Buf = let
    val () = buf_index_borrow(anchor)
    var c: Buf = buf_make(arith_add(bufn_len(anchor), 1))
    val () = buf_append_whole(c, anchor)
    val () = buf_unindex_borrow(anchor)
in
    c
end

fn find_with{nD1,tD1:nat}{a,m,o:nat | m <= a; o <= m; a <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    kind: int
):<1> AnchorTarget = let
    var index = doc_anchor_index_take(d)
    val () = index_prepare(d, index)
    val target = index_find_open(d, index, anchor, m, offset, kind)
    val () = doc_anchor_index_put(d, index)
in
    target
end

fn resolve_nonempty{nD1,tD1:nat}{a,m:pos | m <= a; a <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    anchor: !BufN(a),
    m: int(m)
):<1> AnchorTarget =
    if ieq(bufn_get(anchor, 0), CHAR_CARET) then
        find_with(d, anchor, m, 1, ANCHOR_BLOCK)
    else
        find_with(d, anchor, m, 0, ANCHOR_HEADING)

fn resolve_text{nD1,tD1:nat}{a,m:nat | m <= a; a <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    anchor: !BufN(a),
    m: int(m)
):<1> AnchorTarget =
    if m > 0 then
        resolve_nonempty(d, anchor, m)
    else
        @{found = true, start = 0, finish = doc_text_len(d), marker = 0}

fn resolve_owned{nD1,tD1:nat}(d: !DocOf(nD1, tD1), text: Buf):<1> AnchorTarget = let
    val copy = buf_index_open(text)
    val target = resolve_text(d, copy, bufn_len(copy))
    val () = bufn_free(copy)
in
    target
end

implement doc_resolve_anchor(d, anchor) = resolve_owned(d, anchor_copy(anchor))
