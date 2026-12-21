#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/ascii_scan.hats"
#include "data_ast/span_last_byte.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_anchor.sats"

macdef ANCHORS_ROOM_INITIAL = 8
macdef OWNERS_ROOM_INITIAL = 16

(* The line of the last paragraph seen, or ~2 before the first. *)
typedef RunLine = [l:int | ~2 <= l; l < DOC_LINE_MAX] int(l)

(* Paragraphs of one parent on successive lines: where the first starts and the line of the last. *)
typedef ParagraphRun(n:int) = @{
    parent = NodeRefOf(n),
    start = DocPos,
    line = RunLine
}

(* The offset an owner has to reach: a marker, or the last byte before its line (~1: none). *)
typedef OwnerPoint = [p:int | ~1 <= p; p <= DOC_TEXT_MAX] int(p)

(* Scan back from finish <= t while the byte before it is whitespace / an id
   byte: every byte read is below finish, so below t, and finish itself is the measure;
   finish <= start leaves finish unchanged, and no scan passes start. *)
fun trim_end{n,t,s:nat}{f:nat | f <= t} .<f>. (
    d: !DocOf(n, t),
    start: int(s),
    finish: int(f)
):<1> [r:nat | r <= f; (f <= s && r == f) || (f > s && s <= r)] int(r) =
    if finish <= start then
        finish
    else let
        val f1 = finish - 1
    in
        if is_text_blank(doc_byte_at(d, f1)) then
            trim_end(d, start, f1)
        else
            finish
    end

fun label_start{n,t,s:nat}{f:nat | f <= t} .<f>. (
    d: !DocOf(n, t),
    start: int(s),
    finish: int(f)
):<1> [r:nat | r <= f] int(r) =
    if finish <= start then
        finish
    else let
        val f1 = finish - 1
    in
        if is_block_id_byte(doc_byte_at(d, f1)) then
            label_start(d, start, f1)
        else
            finish
    end

(* A caret before a label [label, endpos) that is not empty, at the line start or after
   whitespace. *)
fn marker_valid{n,t:nat}{s:nat}{e,l:nat | l <= e; e <= t}(
    d: !DocOf(n, t),
    start: int(s),
    label: int(l),
    endpos: int(e)
):<1> [b:bool | ~b || (1 <= l && l < e)] bool(b) =
    if endpos <= label then
        false
    else if label < 1 then
        false
    else let
        val marker = label - 1
    in
        if marker < start then
            false
        else if ine(doc_byte_at(d, marker), CHAR_CARET) then
            false
        else if marker = start then
            true
        else if marker < 1 then
            false
        else if is_text_blank(doc_byte_at(d, marker - 1)) then
            true
        else
            false
    end

(* The marker of a line, ~1 when it has none, and the end of its label, which is not empty. *)
typedef LineMarker(t:int) = [m:int; f:nat | ~1 <= m; f <= t; m == ~1 || m + 1 < f] @{
    marker = int(m),
    finish = int(f)
}

(* The line [start, finish); one that ends past the text has no marker. *)
fn line_marker{n,t:nat}{s:nat}(d: !DocOf(n, t), start: int(s), finish: Sz):<1> LineMarker(t) =
    if finish > doc_text_len(d) then
        @{marker = ~1, finish = 0}
    else let
        val endpos = trim_end(d, start, finish)
        val label = label_start(d, start, endpos)
    in
        if marker_valid(d, start, label, endpos) then
            @{marker = label - 1, finish = endpos}
        else
            @{marker = ~1, finish = 0}
    end

(* How well a node owns a marker: 0 for one that never does. *)
typedef OwnerRank = [r:nat | r <= 3] int(r)

fn block_rank(kind: NodeKind):<1> OwnerRank =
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

(* The nodes that hold the scan's offset, outermost first: k of the c allocated, each one of the
   first u nodes of the table. *)
datavtype Owners(n:int,u:int) =
    | OwnersNone(n, u)
    | {k,c:nat | k <= c; k <= u; 1 <= c; c <= SZ_MAX}{l:addr} OwnersOf(n, u) of (
          arrayptr(natLt(n), l, c),
          int(c),
          int(k)
      )

fn owners_free{n,u:nat}(owners: Owners(n, u)):<1> void =
    case+ owners of
    | ~OwnersNone() => ()
    | ~OwnersOf(nodes, room, _) => mem_array_free(nodes, i2sz(room))

(* The owners [0, k) that end after point: the ones at the top that do not are dropped, and every
   drop shortens the stack, so k is the measure. *)
fun owners_kept{n,t:nat}{l:addr}{c,k:nat | k <= c} .<k>. (
    d: !DocOf(n, t),
    nodes: !arrayptr(natLt(n), l, c),
    k: int(k),
    point: OwnerPoint
):<1> [r:nat | r <= k] int(r) =
    if k = 0 then
        0
    else let
        val top = arrayptr_get_at_gint<natLt(n)>(nodes, k - 1)
    in
        if doc_node_end_at(d, top) <= point then
            owners_kept(d, nodes, k - 1, point)
        else
            k
    end

fn owners_trim{n,t,u:nat}(d: !DocOf(n, t), owners: &Owners(n, u) >> _, point: OwnerPoint):<1> void =
    case+ owners of
    | @OwnersNone() => fold@(owners)
    | @OwnersOf(nodes, room, k) => let
            val kept = owners_kept(d, nodes, k, point)
            val () = k := kept
        in
            fold@(owners)
        end

(* The scan passes node u, which joins the owners: a full stack doubles. *)
fn owners_push{n,u:nat | u < n; n <= DOC_NODE_MAX}(
    owners: &Owners(n, u) >> Owners(n, u + 1),
    node: int(u)
):<1> void =
    case+ owners of
    | ~OwnersNone() => let
            val nodes = mem_array_make_elt<natLt(n)>(i2sz(OWNERS_ROOM_INITIAL), node)
        in
            owners := OwnersOf(nodes, OWNERS_ROOM_INITIAL, 1)
        end
    | ~OwnersOf(nodes, room, k) =>
        if k < room then let
            val () = arrayptr_set_at_gint<natLt(n)>(nodes, k, node)
        in
            owners := OwnersOf(nodes, room, k + 1)
        end else let
            val wider = room + min(room, SZ_MAX_VALUE - room)
            val grown = mem_array_grow<natLt(n)>(nodes, i2sz(room), i2sz(wider), node)
        in
            owners := OwnersOf(grown, wider, k + 1)
        end

(* The scan passes node u, which owns nothing. *)
fn owners_pass{n,u:nat}(owners: &Owners(n, u) >> Owners(n, u + 1)):<1> void =
    case+ owners of
    | ~OwnersNone() => owners := OwnersNone()
    | ~OwnersOf(nodes, room, k) => owners := OwnersOf(nodes, room, k)

fn paragraph_extend{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    node: int(i),
    run: &ParagraphRun(n) >> _
):<1> void =
    if not(is_kind(doc_node_kind_at(d, node), KPara)) then
        ()
    else let
        val start = doc_node_start_at(d, node)
        val finish = doc_node_end_at(d, node)
        val parent = doc_node_parent_at(d, node)
        val line = doc_line_of(d, start)
        val connected = parent = run.parent andalso line = run.line + 1
        val run_start = (if connected then run.start else start): DocPos
    in
        run := @{
            parent = parent,
            start = run_start,
            line = doc_line_of(d, span_last_byte(start, finish))
        }
    end

(* The node cursor c walks the table: the nodes not yet visited (n - c) are the measure. The
   result is the first node not consumed (n when every node was). *)
fun owner_advance{n,t:nat | n <= DOC_NODE_MAX}{c:nat | c <= n} .<n-c>. (
    d: !DocOf(n, t),
    nn: int(n),
    owners: &Owners(n, c) >> Owners(n, r),
    c: int(c),
    point: OwnerPoint,
    run: &ParagraphRun(n) >> _
):<1> #[r:nat | r <= n] int(r) =
    if c >= nn then
        c
    else let
        val st = doc_node_start_at(d, c)
    in
        if st > point then
            c
        else let
            val () = owners_trim(d, owners, st)
            val () = paragraph_extend(d, c, run)
        in
            if block_rank(doc_node_kind_at(d, c)) > 0 then let
                val () = owners_push(owners, c)
            in
                owner_advance(d, nn, owners, c + 1, point, run)
            end else let
                val () = owners_pass(owners)
            in
                owner_advance(d, nn, owners, c + 1, point, run)
            end
        end
    end

(* The scan of the table for the markers' owners: the owners at its offset, the first node it has
   not visited and the last paragraphs seen. *)
datavtype OwnerScan(n:int) =
    {u:nat | u <= n} OwnerScan(n) of (Owners(n, u), int(u), ParagraphRun(n))

fn scan_advance{n,t:nat}(
    d: !DocOf(n, t),
    scan: &OwnerScan(n) >> _,
    point: OwnerPoint
):<1> void = let
    prval () = doc_bounds(d)
    val nn = doc_node_count(d)
    val+ @OwnerScan(owners, cursor, run) = scan
    val next = owner_advance(d, nn, owners, cursor, point, run)
    val () = cursor := next
    val () = owners_trim(d, owners, point)
in
    fold@(scan)
end

fn scan_free{n:nat}(scan: OwnerScan(n)):<1> void = let
    val+ ~OwnerScan(owners, _, _) = scan
in
    owners_free(owners)
end

(* Does a code block among the owners [i, k) hold the marker? *)
fun owners_in_code{n,t:nat}{l:addr}{c,k,i:nat | i <= k; k <= c; c <= SZ_MAX} .<k-i>. (
    d: !DocOf(n, t),
    nodes: !arrayptr(natLt(n), l, c),
    k: int(k),
    i: int(i),
    marker: DocPos
):<1> bool =
    if i >= k then
        false
    else let
        val node = arrayptr_get_at_gint<natLt(n)>(nodes, i)
    in
        if is_kind(doc_node_kind_at(d, node), KCode) andalso marker < doc_node_end_at(d, node) then
            true
        else
            owners_in_code(d, nodes, k, i + 1, marker)
    end

(* The innermost of the owners [i, k) of the highest rank, or best when none ranks as high. *)
fun owners_best{n,t:nat}{l:addr}{c,k,i:nat | i <= k; k <= c; c <= SZ_MAX} .<k-i>. (
    d: !DocOf(n, t),
    nodes: !arrayptr(natLt(n), l, c),
    k: int(k),
    i: int(i),
    best: NodeRefOf(n),
    rank: OwnerRank
):<1> NodeRefOf(n) =
    if i >= k then
        best
    else let
        val node = arrayptr_get_at_gint<natLt(n)>(nodes, i)
        val candidate = block_rank(doc_node_kind_at(d, node))
    in
        if candidate >= rank then
            owners_best(d, nodes, k, i + 1, node, candidate)
        else
            owners_best(d, nodes, k, i + 1, best, rank)
    end

(* What owns a marker: nothing may (it is code), or the node (~1: its line alone); and where the
   last paragraphs seen start. *)
typedef MarkerOwner(n:int) = @{
    code = bool,
    node = NodeRefOf(n),
    run_start = DocPos
}

fn scan_owner{n,t:nat}(
    d: !DocOf(n, t),
    scan: !OwnerScan(n),
    marker: DocPos
):<1> MarkerOwner(n) = let
    val+ OwnerScan(owners, _, run) = scan
in
    case+ owners of
    | OwnersNone() => @{code = false, node = ~1, run_start = run.start}
    | OwnersOf(nodes, _, k) => @{
            code = owners_in_code(d, nodes, k, 0, marker),
            node = owners_best(d, nodes, k, 0, ~1, 0),
            run_start = run.start
        }
end

(* What the room of an index holds past its entries. *)
fn entry_blank():<> AnchorEntry =
    @{
        kind = ANCHOR_BLOCK,
        labelStart = 0,
        labelFinish = 0,
        target = @{start = 0, finish = 0, marker = 0}
    }

fn anchors_free{n:nat}(anchors: AnchorsOf(n)):<1> void = let
    val+ ~AnchorsOf(entries, room, _) = anchors
in
    mem_array_free(entries, i2sz(room))
end

implement anchor_index_free(index) =
    case+ index of
    | ~AnchorsUnbuilt() => ()
    | ~AnchorsBuilt(anchors) => anchors_free(anchors)

(* One more entry; a full index doubles. *)
fn anchors_append{n:nat | n < SZ_MAX}(
    anchors: &AnchorsOf(n) >> AnchorsOf(n + 1),
    entry: AnchorEntry
):<1> void = let
    val+ ~AnchorsOf(entries, room, n) = anchors
in
    if n < room then let
        val () = arrayptr_set_at_gint<AnchorEntry>(entries, n, entry)
    in
        anchors := AnchorsOf(entries, room, n + 1)
    end else let
        val wider = max(ANCHORS_ROOM_INITIAL, room + min(room, SZ_MAX_VALUE - room))
        val grown = mem_array_grow<AnchorEntry>(entries, i2sz(room), i2sz(wider), entry)
    in
        anchors := AnchorsOf(grown, wider, n + 1)
    end
end

(* The target of a marker the node owns (~1: the line of the point does): a paragraph starts where
   its run does. *)
fn marker_target{n,t:nat}(
    d: !DocOf(n, t),
    node: NodeRefOf(n),
    point: OwnerPoint,
    start: DocPos,
    marker: DocPos,
    finish: DocPos,
    run_start: DocPos
):<1> AnchorSpan =
    if node < 0 then (
        if point >= 0 then let
            val line = doc_line_of(d, point)
        in
            @{start = doc_line_start(d, line), finish = finish, marker = marker}
        end else
            @{start = start, finish = finish, marker = marker}
    ) else if is_kind(doc_node_kind_at(d, node), KPara) then
        @{start = run_start, finish = doc_node_end_at(d, node), marker = marker}
    else
        @{start = doc_node_start_at(d, node), finish = doc_node_end_at(d, node), marker = marker}

(* The block entry of the marker at m, whose label ends at labelFinish, on the line
   [start, finish): appended unless the marker is code. *)
fn block_entry_append{n,t,k:nat | k < SZ_MAX}{s,m,f:nat | s <= t; m + 1 < f; f <= t}(
    d: !DocOf(n, t),
    anchors: &AnchorsOf(k) >> AnchorsOf(r),
    scan: &OwnerScan(n) >> _,
    start: int(s),
    marker: int(m),
    finish: DocPos,
    labelFinish: int(f)
):<1> #[r:nat | k <= r; r <= k + 1] void = let
    prval () = doc_bounds(d)
    val content = trim_end(d, start, marker)
    val point = (
        if content > start then
            marker
        else
            trim_end(d, 0, start) - 1
    ): OwnerPoint
    val () = scan_advance(d, scan, point)
    val owner = scan_owner(d, scan, marker)
in
    if owner.code then
        ()
    else
        anchors_append(
            anchors,
            @{
                kind = ANCHOR_BLOCK,
                labelStart = marker + 1,
                labelFinish = labelFinish,
                target = marker_target(d, owner.node, point, start, marker, finish, owner.run_start)
            }
        )
end

(* The entry of a line's marker, when it has one: a line that starts past the text has none. *)
fn line_entry_append{n,t,k:nat | k < SZ_MAX}(
    d: !DocOf(n, t),
    anchors: &AnchorsOf(k) >> AnchorsOf(r),
    scan: &OwnerScan(n) >> _,
    start: Sz,
    finish: Sz
):<1> #[r:nat | k <= r; r <= k + 1] void = let
    val found = line_marker(d, start, finish)
    val marker = found.marker
in
    if marker < 0 then
        ()
    else if start > doc_text_len(d) then
        ()
    else
        block_entry_append(d, anchors, scan, start, marker, finish, found.finish)
end

(* The lines [line, n) of n <= DOC_LINE_MAX: the lines left are the measure, and each adds one
   entry at most. *)
fun block_entries{n,t:nat}{l,nl,k:nat | l <= nl; nl <= DOC_LINE_MAX; k <= l} .<nl-l>. (
    d: !DocOf(n, t),
    anchors: &AnchorsOf(k) >> AnchorsOf(r),
    scan: &OwnerScan(n) >> _,
    line: int(l),
    nlines: int(nl)
):<1> #[r:nat | r <= nl] void =
    if line >= nlines then
        ()
    else let
        prval () = doc_bounds(d)
        val next = line + 1
        val start = doc_line_start(d, line)
        val finish = (
            if next < nlines then
                doc_line_start(d, next)
            else
                doc_text_len(d)
        ): Sz
        val () = line_entry_append(d, anchors, scan, start, finish)
    in
        block_entries(d, anchors, scan, next, nlines)
    end

(* The entry of a heading, whose label is its content: a content outside the text is none. *)
fn heading_entry_append{n,t,k,i:nat | k < SZ_MAX; i < n}(
    d: !DocOf(n, t),
    anchors: &AnchorsOf(k) >> AnchorsOf(r),
    i: int(i)
):<1> #[r:nat | k <= r; r <= k + 1] void = let
    prval () = doc_bounds(d)
    val start = doc_node_cstart_at(d, i)
    val finish = doc_node_cend_at(d, i)
in
    if finish > doc_text_len(d) then
        ()
    else if start > finish then
        ()
    else let
        val node_end = doc_node_end_at(d, i)
        val fold_end = doc_node_fold_end_at(d, i)
        val label_end = trim_end(d, start, finish)
    in
        anchors_append(
            anchors,
            @{
                kind = ANCHOR_HEADING,
                labelStart = start,
                labelFinish = label_end,
                target = @{
                    start = doc_node_start_at(d, i),
                    finish = max(node_end, fold_end),
                    marker = doc_node_start_at(d, i)
                }
            }
        )
    end
end

fun heading_entries{n,t:nat | n <= DOC_NODE_MAX}{i,k:nat | i <= n; k <= DOC_LINE_MAX + i} .<n-i>. (
    d: !DocOf(n, t),
    nn: int(n),
    anchors: &AnchorsOf(k) >> AnchorsOf(r),
    i: int(i)
):<1> #[r:nat] void =
    if i >= nn then
        ()
    else if is_heading(doc_node_kind_at(d, i)) then let
        val () = heading_entry_append(d, anchors, i)
    in
        heading_entries(d, nn, anchors, i + 1)
    end else
        heading_entries(d, nn, anchors, i + 1)

fn anchors_build{n,t:nat}(d: !DocOf(n, t)):<1> [k:nat] AnchorsOf(k) = let
    prval () = doc_bounds(d)
    var anchors = AnchorsOf(mem_array_make_elt<AnchorEntry>(i2sz(0), entry_blank()), 0, 0)
    var scan: OwnerScan(n) = OwnerScan(OwnersNone(), 0, @{parent = ~1, start = 0, line = ~2})
    val nlines = doc_nlines(d)
    val () = block_entries(d, anchors, scan, 0, nlines)
    val () = scan_free(scan)
    val nn = doc_node_count(d)
    val () = heading_entries(d, nn, anchors, 0)
in
    anchors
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

(* Is the entry's label the text [offset, m) of the anchor? *)
fn label_matches{n,t:nat}{a,m,o:nat | m <= a; o <= m; a <= SZ_MAX}(
    d: !DocOf(n, t),
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    entry: AnchorEntry
):<1> bool = let
    val start = entry.labelStart
    val finish = entry.labelFinish
    val l = finish - start
in
    if finish > doc_text_len(d) then
        false
    else if l = m - offset then
        label_equal(l, d, anchor, start, offset)
    else
        false
end

fun anchors_find
    {nD1,tD1:nat}
    {n,a,m,o:nat | n <= SZ_MAX; m <= a; o <= m; a <= SZ_MAX}
    {l:addr}
    {c,e:nat | e <= n; n <= c}
    .<n-e>.
(
    d: !DocOf(nD1, tD1),
    entries: !arrayptr(AnchorEntry, l, c),
    n: int(n),
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    kind: AnchorKind,
    e: int(e)
):<1> AnchorTarget =
    if e >= n then
        @{found = false, start = 0, finish = 0, marker = 0}
    else let
        val entry = arrayptr_get_at_gint<AnchorEntry>(entries, e)
    in
        if entry.kind = kind andalso label_matches(d, anchor, m, offset, entry) then let
            val target = entry.target
            val start = target.start
            val finish = target.finish
            val marker = target.marker
        in
            @{found = true, start = start, finish = finish, marker = marker}
        end else
            anchors_find(d, entries, n, anchor, m, offset, kind, e + 1)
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

(* The index leaves the document for the look-up; the first one after a parse builds it. *)
fn find_with{nD1,tD1:nat}{a,m,o:nat | m <= a; o <= m; a <= SZ_MAX}(
    d: !DocOf(nD1, tD1),
    anchor: !BufN(a),
    m: int(m),
    offset: int(o),
    kind: AnchorKind
):<1> AnchorTarget = let
    val anchors = (
        case+ doc_anchor_index_take(d) of
        | ~AnchorsBuilt(anchors) => anchors
        | ~AnchorsUnbuilt() => anchors_build(d)
    ): [n:nat] AnchorsOf(n)
    val+ AnchorsOf(entries, _, n) = anchors
    val target = anchors_find(d, entries, n, anchor, m, offset, kind, 0)
    val () = doc_anchor_index_put(d, AnchorsBuilt(anchors))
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
):<1> AnchorTarget = let
    prval () = doc_bounds(d)
in
    if m > 0 then
        resolve_nonempty(d, anchor, m)
    else
        @{found = true, start = 0, finish = doc_text_len(d), marker = 0}
end

fn resolve_owned{nD1,tD1:nat}(d: !DocOf(nD1, tD1), text: Buf):<1> AnchorTarget = let
    val copy = buf_index_open(text)
    val target = resolve_text(d, copy, bufn_len(copy))
    val () = bufn_free(copy)
in
    target
end

implement doc_resolve_anchor(d, anchor) = resolve_owned(d, anchor_copy(anchor))
