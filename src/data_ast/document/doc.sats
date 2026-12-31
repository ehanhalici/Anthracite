staload "mem.sats"
staload "foundation/doc_pixel.sats"
staload "effect/need.sats"
staload "flag.sats"
staload "foundation/instant.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/work_tally.sats"
staload "data_text/caret/caret_step.sats"

(* The document owner, indexed by its node count n and its text length t. A
   function that cannot change them borrows it (d: !Doc, or !DocOf(n, t) when
   it needs the indices); one that can takes &Doc >> Doc (both forgotten) or
   &DocOf(n, t) >> DocOf(m, t) (the text length kept), so an index fetched
   before such a call cannot be used after it. *)
absvtype DocOf(n:int,t:int) = ptr
vtypedef Doc = [n,t:nat] DocOf(n, t)
vtypedef DocText(t:int) = [n:nat] DocOf(n, t)

(* The product bounds the representation itself proves (no runtime step, no assumption): the
   text of t bytes lies in one Buf whose capacity is a size (<= SZ_MAX = 2^30 - 1), the node
   table keeps 64 bytes per node and the line table 4 bytes per line in such a Buf. The text
   bound is the storage bound and the product limit (2^30 - 1 bytes). *)
stadef DOC_TEXT_MAX = SZ_MAX
stadef DOC_NODE_MAX = 16777215
stadef DOC_LINE_MAX = 268435455

macdef DOC_LINE_LIMIT = 268435455 (* the same limit as a value, for the comparison that proves it *)

(* Any held document: its text length and node count are within those bounds. A proof, erased:
   it opens the representation and costs nothing at run time. *)
prfun doc_bounds{n,t:nat}(d: !DocOf(n, t)): [t <= DOC_TEXT_MAX; n <= DOC_NODE_MAX] void

(* A line of the table: the lines are fewer than DOC_LINE_MAX. *)
typedef DocLine = [l:nat | l < DOC_LINE_MAX] int(l)

(* A count of lines, or the place of a line in them: a line, or the one past the last. *)
typedef DocLineCount = [l:nat | l <= DOC_LINE_MAX] int(l)

(* The lines shown as source, from the caret's to the anchor's, in order, or none (~1, ~2). *)
typedef RawFirst = [l:int | ~1 <= l; l < DOC_LINE_MAX] int(l)
typedef RawLast = [l:int | ~2 <= l; l < DOC_LINE_MAX] int(l)

(* The lines shown as source and the one of them the selection began on (a caret alone: its line; ~1 for
   none). What that line shows otherwise, an image, an embed or display math, gives its place to the
   source. The other lines of a selection keep their heights: a selection dragged over them would
   move them away from under the pointer. *)
typedef RawLines = @{
    first = RawFirst,
    last = RawLast,
    edited = RawFirst
}

(* The columns a line is counted to wrap at before it is shaped. *)
typedef WrapCols = [w:int | 25 <= w; w <= 120] int(w)

(* A byte position of a node: a natural number within the text bound. *)
typedef DocPos = [p:nat | p <= DOC_TEXT_MAX] int(p)

(* A byte of the text. *)
typedef DocByte = [v:nat | v < 256] int(v)

(* The change of a length by an edit: bytes inserted minus bytes removed. *)
typedef DocDelta = [d:int | ~SZ_MAX <= d; d <= SZ_MAX] int(d)

(* A count that only grows by one step at a time: a version, a generation, a history length. *)
typedef DocCounter = [c:nat | c <= SZ_MAX] int(c)

(* A node index below the count n / a byte position below the text length t:
   parsed once from a stored word, or from an index another table gave, by node_ix / text_ix (a
   plain branch), then used by the typed readers with no further check. *)
typedef NodeIx(n:int) = [k:nat | k < n] int(k)
typedef TextIx(t:int) = [p:nat | p < t] int(p)

(* Flat results (no box; these run per node and per byte): found => 0 <= at < bound. A case on
   @{found=true,at=k} / @{found=false,at=_} proves k below the bound in the found branch. IxRead
   is what parsing i against the bound n gives: found exactly when i is an index, and then i. *)
typedef IxRead(n:int,i:int) = [b:bool][k:int |
    (b && 0 <= i && i < n && k == i) || (~b && (i < 0 || i >= n) && k == 0)
] @{
    found = bool(b),
    at = int(k)
}

typedef NodeIxRead(n:int) = [b:bool][k:int | (b && k >= 0 && k < n) || (~b && k == 0)] @{
    found = bool(b),
    at = int(k)
}

typedef TextIxRead(t:int) = [b:bool][k:int | (b && k >= 0 && k < t) || (~b && k == 0)] @{
    found = bool(b),
    at = int(k)
}

(* found => the byte value; not found => 0. *)
typedef DocByteRead = [b:bool][v:nat | v < 256; b || v == 0] @{
    found = bool(b),
    at = int(v)
}

fun node_ix{n:nat}{i:int}(n: int(n), i: int(i)):<> IxRead(n, i)
fun text_ix{t:nat}{p:int}(t: int(t), p: int(p)):<> IxRead(t, p)

datatype NodeKind =
    | KNone
    | KPara
    | KH1
    | KH2
    | KH3
    | KH4
    | KH5
    | KH6
    | KUl
    | KOl
    | KLi
    | KQuote
    | KCode
    | KHr
    | KTable
    | KText
    | KWiki
    | KEmbed
    | KTag
    | KTask
    | KFn
    | KFndef
    | KHigh
    | KMath
    | KMathb
    | KFm
    | KImage
    | KTd
    | KBold
    | KItalic
    | KStrike
    | KLink
    | KMark
    | KRaw
    | KInfo
    | KEscape
    | KCodeSpan
    | KUrl
    | KHtmlBlock
    | KHtmlInline
    | KBreak
    | KComment
    | KBlockId
    | KCallout
    | KCalloutHead
    | KTableRow
    | KTableCell
    | KTableDelim
    | KLinkDest
    | KLinkTitle
    | KWikiTarget
    | KWikiHeading
    | KWikiBlock
    | KWikiAlias
    | KFnInline
    | KMathBlock
    | KDirective

(* A node index, or ~1 for "no node" (no parent, no sibling, no child, nothing
   added): the only negative value. *)
typedef NodeRef = [r:int | r >= ~1] int(r)

(* The same bound to its document: a node of a table of n nodes, or ~1. The table only grows while
   it is parsed (doc_node_add), so a reference stays one of the grown table. *)
typedef NodeRefOf(n:int) = [r:int | ~1 <= r; r < n] int(r)

(* The stored code of a kind: 0..90. *)
typedef KindCode = [c:nat | c <= 90] int(c)

fun kind_of(c: KindCode):<> NodeKind
fun kind_code(k: NodeKind):<> KindCode
(* The heading of level 1 .. 6. *)
fun heading_kind(level: [l:int | 1 <= l; l <= 6] int(l)):<> NodeKind
fun is_kind(k: NodeKind, expect: NodeKind):<1> bool
(* A block drawn inside its own frame: code, quote, callout, front matter. *)
fun is_delimited_block(k: NodeKind):<1> bool
fun is_heading(k: NodeKind):<> bool
fun is_inline(k: NodeKind):<> bool
(* A block whose height is its picture's, note's or formula's, not that of its lines: the layout
   does not work it out, so a folded one is given height 0 by the fold sweep. *)
fun has_own_height(k: NodeKind):<> bool

(* A set of style bits: the thirteen STYLE_ masks of data_ast/syntax/ast.sats, STYLE_BOLD (1) to
   STYLE_SUP (4096), so every set lies below 8192. *)
stadef STYLE_BITS_LIMIT = 8192
typedef StyleBits = [s:nat | s < STYLE_BITS_LIMIT] int(s)

(* The style bits of node i; the bits mean what the STYLE_ masks of the caller say. *)
fun ast_style{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> StyleBits

datatype TaskMark =
      TaskTodo
    | TaskDone
    | TaskProgress
    | TaskOther

fun task_mark_of(c: DocByte):<1> TaskMark
fun task_next_mark(m: TaskMark):<> TaskMark
(* The byte written inside the brackets: a byte value. *)
fun task_mark_byte(m: TaskMark):<> DocByte

(* The flags of a node: the FL_ bits of data_ast/syntax/ast.sats, FL_CLOSED (1) to FL_LINE_HIDDEN
   (524288), so every set lies below 2^20. *)
stadef NODE_FLAGS_LIMIT = 1048576
typedef NodeFlags = [f:nat | f < NODE_FLAGS_LIMIT] int(f)

(* What a node carries besides its range: a heading level, a fence length, a table column, a callout
   fold code, or the height of a picture in pixels. Never negative. *)
typedef NodeAux = [a:nat] int(a)

(* The nesting depth of a node: below the node limit (MAX_NODES), a parent precedes its child. *)
typedef NodeDepth = [c:nat | c <= 2000000] int(c)

(* One yes / no word of a node. *)
typedef NodeBit = [b:nat | b <= 1] int(b)

(* A node of a table of n nodes. Its links name nodes of the same table (or none), subend is the
   node after its last descendant, and its positions are positions of a text. A record of a table is
   also one of any longer table, so the table grows without touching what it holds. *)
typedef NodeRec(n:int) = @{
    kind = KindCode,
    start = DocPos,
    finish = DocPos,
    cstart = DocPos,
    cend = DocPos,
    depth = NodeDepth,
    parent = NodeRefOf(n),
    next_sib = NodeRefOf(n),
    first_child = NodeRefOf(n),
    subend = natLte(n),
    aux = NodeAux,
    flags = NodeFlags,
    collapsed = NodeBit,
    hidden = NodeBit,
    foldable = NodeBit
}

(* Node field readers by a node index i < n: every range below is that of the stored record. The
   height and y come from the layout table as document coordinates. *)
fun doc_node_kind_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeKind
fun doc_node_start_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> DocPos
fun doc_node_end_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> DocPos
fun doc_node_depth_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeDepth
fun doc_node_collapsed_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> Toggle
fun doc_node_parent_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeRefOf(n)
fun doc_node_first_child_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeRefOf(n)
fun doc_node_next_sib_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeRefOf(n)
fun doc_node_hidden_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> Toggle
fun doc_node_aux_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeAux
fun doc_node_cstart_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> DocPos
fun doc_node_cend_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> DocPos
(* The node's y and height as document coordinates (foundation/doc_pixel.sats). *)
fun doc_node_top_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> DocPx
fun doc_node_extent_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> DocPx
fun doc_node_subend_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> natLte(n)
fun doc_node_flags_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<!ntm> NodeFlags
fun doc_node_set_aux_at{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    aux: NodeAux
):<!ntm,!wrt> void
fun doc_node_set_next_sib_at{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    sib: NodeRefOf(n)
):<!ntm,!wrt> void

(* No-op that forgets the indices: a branch that did not mutate calls it so both
   branches of an if end with the same (existential) owner type. *)
fun doc_forget{n,t:nat}(d: &DocOf(n, t) >> Doc):<> void
(* Add a node: its index (the old node count n), or ~1 when no node was added (an
   empty or out-of-text range, or the node limit, which also records ParseNodeLimit). The parent
   and the previous sibling are nodes of the table, or none, by their type. *)
fun doc_node_add{n,t:nat}(
    d: &DocOf(n, t) >> DocOf(m, t),
    kind: NodeKind,
    st: DocPos,
    en: DocPos,
    parent: NodeRefOf(n),
    prev_sib: NodeRefOf(n),
    aux: NodeAux,
    flags: NodeFlags
):<1> #[m:nat | n <= m] NodeRefOf(m)
(* Close node i: end, content start/end and the sub-end (the node count). The reference
   doc_node_add returned: none (the add was refused, its reason already recorded) closes nothing. *)
fun doc_node_close{n,t:nat}(
    d: !DocOf(n, t),
    i: NodeRefOf(n),
    en: DocPos,
    cs: DocPos,
    ce: DocPos
):<!ntm,!wrt> void
(* The first child of node i of the given kind, or ~1 when there is none. *)
fun doc_find_child{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    kind: NodeKind
):<1> NodeRefOf(n)
fun doc_ver{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> [v:nat] int(v)
fun doc_bump_ver{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm,!wrt> void
fun doc_clear_nodes{n,t:nat}(d: &DocOf(n, t) >> DocOf(0, t)):<1> void

(* The node table an incremental parse takes out of the document: n nodes in room for c, with the
   layout record (y and height) each had. The parse puts back the nodes the edit left alone. *)
typedef NodeGeometry = @{
    top = DocPx,
    extent = DocPx
}

datavtype OldNodes(int) =
    | {n,c:nat | n <= c; c <= DOC_NODE_MAX}{l,g:addr} OldNodes(n) of (
          arrayptr(NodeRec(n), l, c),
          arrayptr(NodeGeometry, g, n),
          int(c),
          int(n)
      )

(* The table leaves the document, which is then as doc_clear_nodes leaves it. *)
fun doc_nodes_take{n,t:nat}(d: &DocOf(n, t) >> DocOf(0, t)):<1> OldNodes(n)
(* A table of no nodes: what a whole parse meets again. *)
fun old_nodes_none():<1> OldNodes(0)
fun old_nodes_free{n:nat}(old: OldNodes(n)):<1> void
fun old_node_at{n:nat}{i:nat | i < n}(old: !OldNodes(n), i: int(i)):<!ntm> NodeRec(n)
(* A node of an old table added again as the next node, with its layout record: st .. ce are its
   positions after the edit and parent its parent in this table. It has no sibling and no child yet
   (doc_node_relink). Refused as doc_node_add refuses. *)
fun doc_node_readd{n,t,o:nat}{i:nat | i < o}(
    d: &DocOf(n, t) >> DocOf(m, t),
    old: !OldNodes(o),
    i: int(i),
    st: DocPos,
    en: DocPos,
    cs: DocPos,
    ce: DocPos,
    parent: NodeRefOf(n)
):<1> #[m:nat | n <= m] NodeRefOf(m)
fun doc_node_relink{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    next_sib: NodeRefOf(n),
    first_child: NodeRefOf(n),
    subend: natLte(n)
):<!ntm,!wrt> void

fun doc_open():<1> Doc

(* ---- The note on disk ------------------------------------------------------------

   An edit is kept in memory and in the note's unsaved copy; the note itself is written only
   after a pause (the shell's autosave) or when asked. While edits are unwritten the document
   keeps the note as it was on disk when they began (base): the base of a three-way merge
   when another program changes the note. *)
datatype DocConflict =
    | DocInSync
    (* the note changed on disk under unwritten edits: the merge is to be asked for *)
    | DocConflicted
    (* the note was removed on disk: nothing is written until the user saves *)
    | DocRemoved
    (* the user put the merge off: nothing is written until it is asked again *)
    | DocPostponed

fun doc_conflict{n,t:nat}(d: !DocOf(n, t)):<> DocConflict
fun doc_set_conflict{n,t:nat}(d: !DocOf(n, t), c: DocConflict):<!wrt> void
(* Whether the shell has looked at the unsaved copy of a freshly loaded note. *)
fun doc_adopted{n,t:nat}(d: !DocOf(n, t)):<> bool
fun doc_set_adopted{n,t:nat}(d: !DocOf(n, t)):<!wrt> void
(* When the last unwritten edit was made; 0 when everything is on disk. *)
fun doc_unsaved_at{n,t:nat}(d: !DocOf(n, t)):<> Instant
fun doc_set_unsaved{n,t:nat}(d: !DocOf(n, t), at: Instant):<!wrt> void
(* The document takes b as its base. *)
fun doc_set_base{n,t:nat}(d: !DocOf(n, t), b: Buf):<1> void
fun doc_base_copy{n,t:nat}(d: !DocOf(n, t), dst: &Buf >> _):<1> void
fun doc_base_equals{n,t:nat}(d: !DocOf(n, t), b: !Buf):<1> bool
fun doc_text_equals{n,t:nat}(d: !DocOf(n, t), b: !Buf):<1> bool
(* The stamp of the file this program wrote as the note, held for the changes the watcher will tell of
   that write: taken once for each, so any change told after them is another program's. *)
fun doc_own_write_hold{n,t:nat}(d: !DocOf(n, t), stamp: FileStamp, changes: OwnChanges):<!wrt> void
fun doc_own_write_forget{n,t:nat}(d: !DocOf(n, t)):<!wrt> void
fun doc_own_write_take{n,t:nat}(d: !DocOf(n, t)):<!wrt> Option_vt(FileStamp)
(* Everything is on disk: no unwritten edit, no base, no conflict. *)
fun doc_mark_saved{n,t:nat}(d: !DocOf(n, t)):<1> void
(* Comparison-only token; never dereference it. Text edits invalidate it. *)
fun doc_identity{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> ptr
fun doc_request_jump{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: NodeRef):<!wrt> void
(* The requested jump line, or ~1 when none is pending; it is taken (cleared). *)
fun doc_take_jump{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> NodeRef

(* Where a view of the document starts: a line and how far its top is scrolled off. The height of a line is known once it was
   laid out, so a place in pixels alone names another line after the document is opened again. *)
typedef DocPlace = @{
    line = [l:nat | l < DOC_LINE_MAX] int(l),
    within = DocY
}

(* The place of a view scrolled to y: the one still asked for (y is then within its line), else what the last layout has
   there; a document not laid out yet has y in its first line. *)
fun doc_place_of{nD1,tD1:nat}(d: !DocOf(nD1, tD1), y: DocY):<1> DocPlace
(* The next drawn frame starts at this line, scrolled further by what the view is scrolled to. *)
fun doc_request_place{nD1,tD1:nat}{l:nat | l < DOC_LINE_MAX}(
    d: !DocOf(nD1, tD1),
    line: int(l)
):<!wrt> void
(* The line asked for, or ~1 when none is; it is taken (cleared). *)
fun doc_take_place{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [l:int | ~1 <= l; l < DOC_LINE_MAX] int(l)
(* A keyboard caret motion or text edit asks the next drawn frame to scroll the least amount
   that brings the caret's visual row fully into view; a wheel or scrollbar scroll drops the
   request (doc_drop_follow), so the view never snaps back to the caret on its own. *)
fun doc_request_follow{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm,!wrt> void
fun doc_drop_follow{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm,!wrt> void
(* Whether a caret follow is pending; it is taken (cleared). *)
fun doc_take_follow{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!wrt> bool
fun doc_is_md{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<> Toggle
fun doc_set_md{nD1,tD1:nat}(d: !DocOf(nD1, tD1), is_md: Toggle):<!wrt> void
fun doc_embed_level{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> [l:nat] int(l)
fun doc_set_embed_level{nD1,tD1:nat}(d: !DocOf(nD1, tD1), level: Nat):<!wrt> void
(* The work the document still held (doc_work.sats): the caller hands it on. *)
fun doc_free(d: Doc):<1> PendingWork
fun doc_touch{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
(* The caret and the anchor are byte positions of the text: doc_set_caret_* clamp into it and
   every edit keeps them inside. *)
fun doc_caret{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> [c:nat | c <= tD1; c <= DOC_TEXT_MAX] int(c)
fun doc_anchor{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> [a:nat | a <= tD1; a <= DOC_TEXT_MAX] int(a)

(* The selection: the bytes between the caret and the anchor, in order. *)
typedef SelSpan(t:int) = [a,b:nat | a <= b; b <= t] @{
    start = int(a),
    finish = int(b)
}

fun doc_selection{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> SelSpan(tD1)
fun doc_cursor_active{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> bool
fun doc_set_cursor_active{nD1,tD1:nat}(d: !DocOf(nD1, tD1), active: Toggle):<!wrt> void
(* read: the read view, which shows no line as source. *)
fun doc_raw_lines{nD1,tD1:nat}(d: !DocOf(nD1, tD1), read: Toggle):<1> @(RawFirst, RawLast)
fun doc_raw_shown{nD1,tD1:nat}(d: !DocOf(nD1, tD1), read: Toggle):<1> RawLines
fun doc_line_is_preview{nD1,tD1:nat}(d: !DocOf(nD1, tD1), read: Toggle, line: DocLine):<1> bool
fun doc_line_heading_kind{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: DocLine):<1> NodeKind

(* The line height scale of a heading, num / den: at most 2 (H1: 7 / 4). *)
typedef HeadingScale = [n,d:pos | n <= 2 * d; d <= 20] @(int(n), int(d))

fun doc_heading_scale_of(k: NodeKind):<1> HeadingScale
(* Heading pads are pixel constants: a top pad at most 14, a bottom pad at most 10. *)
fun doc_heading_top_pad_of(k: NodeKind):<1> [p:nat | p <= 14] int(p)
fun doc_heading_bottom_pad_of(k: NodeKind):<1> [p:nat | p <= 10] int(p)
(* The pad above a heading of kind k on this line: its own top pad, and for every line but the
   first also the gap that separates it from the section before (24). *)
fun doc_heading_line_top_pad(line: DocLine, k: NodeKind):<1> [p:nat | p <= 38] int(p)
(* Does a list item holding node i open on the node's own line? *)
fun doc_node_on_list_line{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> bool
fun doc_node_in_quote{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> bool
(* The caret to position i, or to the end of a text shorter than that (the position may come from
   another text: the one before an edit, a restored session). *)
fun doc_set_caret_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: Nat):<!ntm,!wrt> void
fun doc_set_caret_extend{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: Nat):<!ntm,!wrt> void
(* The n bytes at the C address p, copied once; a range past SZ_MAX stops the process (mem). *)
fun doc_insert(d: &Doc >> Doc, p: ptr, n: Nat):<1> void
(* The bytes of src, all of them. *)
fun doc_insert_buf(d: &Doc >> Doc, src: !Buf):<1> void
(* The caret motions and the delete keys a note shares with the one-line boxes: the rules are
   caret_step.sats's. A cut records an undo step. *)
fun doc_caret_step{nD1,tD1:nat}(d: !DocOf(nD1, tD1), motion: CaretMotion):<1> void
(* The step an arrow key means beside the caret (step_on_screen). *)
fun doc_step_on_screen{nD1,tD1:nat}(d: !DocOf(nD1, tD1), step: CaretStep):<1> CaretStep
fun doc_cut_step(d: &Doc >> Doc, step: CaretStep):<1> void
fun doc_backspace(d: &Doc >> Doc):<1> void
fun doc_delete(d: &Doc >> Doc):<1> void
(* The bytes [start, finish) of the text, as one undo step; what lies past the text is not there to
   delete. *)
fun doc_delete_range(d: &Doc >> Doc, start: Nat, finish: Nat):<1> void
fun doc_undo(d: &Doc >> Doc):<1> void
fun doc_redo(d: &Doc >> Doc):<1> void
fun doc_wrap(d: &Doc >> Doc, pre: string, plen: Sz, suf: string, suflen: Sz):<1> void
fun doc_up_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_up_select{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_down_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_down_select{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_home_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_home_select{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_end_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_end_select{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_select_word_at{nD1,tD1:nat}(d: !DocOf(nD1, tD1), pos: Nat):<1> bool
(* The caret to the start of the nearest blank (empty or whitespace-only) line above / below
   the caret line, skipping the blank run it stands in (paragraph motion); the start / end of
   the text when there is none. *)
fun doc_para_up_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_para_up_select{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_para_down_move{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_para_down_select{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_page_up_move{nD1,tD1:nat}{k:nat}(d: !DocOf(nD1, tD1), nlines: int(k)):<1> void
fun doc_page_up_select{nD1,tD1:nat}{k:nat}(d: !DocOf(nD1, tD1), nlines: int(k)):<1> void
fun doc_page_down_move{nD1,tD1:nat}{k:nat}(d: !DocOf(nD1, tD1), nlines: int(k)):<1> void
fun doc_page_down_select{nD1,tD1:nat}{k:nat}(d: !DocOf(nD1, tD1), nlines: int(k)):<1> void
(* The bytes copied (0 for an empty range or a dst with no room): at most the capacity of dst. *)
fun doc_slice_buf{nD1,tD1:nat}(d: !DocOf(nD1, tD1), a: Nat, b: Nat, dst: !Buf):<1> Sz
fun doc_text{nD1,tD1:nat}(d: !DocOf(nD1, tD1), dst: &Buf >> _):<1> void
(* dst becomes the bytes [a, e) of the text: the length is e - a, the capacity only grows. *)
fun doc_text_range{nD1,tD1:nat}{a,e:nat | a <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    a: int(a),
    e: int(e),
    dst: &Buf >> _
):<1> void
(* Note bytes enter a document as a NoteText (effect/need.sats), admitted once here. *)
fun doc_note_admit(b: Buf):<1> NoteAdmit
fun doc_note_free(note: NoteText):<1> void
(* The document becomes the note's text; path names it (Markdown mode by its extension). Nothing
   is logged here: the caller logs the load (doc_loaded_log). *)
fun doc_load_note(d: &Doc >> Doc, path: string, note: NoteText):<1> void

(* What loading a note came to: its text installed, no note at the path, or the door's rejection
   (missing, unreadable, too large, not valid UTF-8). A note that is not installed leaves the
   document unchanged. *)
datavtype DocLoad =
    | DocLoaded of ()
    | DocLoadMissing of ()
    | DocLoadRejected of IngressError

(* The core does not read notes: the shell answers a NeedNote (effect/need.sats) and the
   document is built from the answer. Nothing is logged here: the outcome is returned and the
   caller logs it (doc_load_log). *)
fun doc_load_read(d: &Doc >> Doc, path: string, r: NoteRead):<1> DocLoad
fun doc_load_free(load: DocLoad):<> void
(* The request that saves the text of d at path (target: the note, its unsaved copy, or the
   note with its copy removed); the door logs how it went (effect/need.sats, WriteTo). *)
fun doc_save_need{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    path: string,
    target: WriteTo
):<1> Need(nk_write)
(* Whether the save a doc_save_need asked for was written. *)
fun doc_saved(a: Answer(nk_write)):<> Effected
fun doc_nlines{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> [n:nat | n <= DOC_LINE_MAX] int(n)
(* Line geometry: the start offset of line i, its y and its step as document coordinates, each 0
   for a line past the table (a negative stored word is reported and read as 0). *)
fun doc_line_start{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: Nat):<1> Sz
fun doc_line_top{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: Nat):<1> DocPx
fun doc_line_extent{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: Nat):<1> DocPx
(* The line holding the byte off: a line of the table, or 0. *)
fun doc_line_of{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: DocPos):<1> DocLine
(* doc_line_of(d, off) found by walking forward from `line`: a sweep over offsets that do not
   fall (nodes in order) passes its last answer as `line` and pays O(lines passed) instead of a
   search per offset. An offset before the start of `line`, or a line past the table, is
   answered by doc_line_of itself, so the result never depends on the cursor. *)
fun doc_line_from{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: DocLine, off: DocPos):<1> DocLine
fun doc_set_flash{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: Nat, until: Deadline):<!wrt> void
fun doc_set_flash_span{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: Nat,
    start: Nat,
    finish: Nat,
    until: Deadline
):<!wrt> void
fun doc_get_flash_span{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    now: Instant,
    out_st: &Nat? >> Nat,
    out_en: &Nat? >> Nat
):<1> NodeRef
fun doc_nnodes{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> [n:nat | n <= DOC_NODE_MAX] int(n)
(* The counts as static indices: the node count n and the text length t. *)
fun doc_node_count{n,t:nat}(d: !DocOf(n, t)):<!ntm> [n <= DOC_NODE_MAX] int(n)
fun doc_text_len{n,t:nat}(d: !DocOf(n, t)):<!ntm> [t <= DOC_TEXT_MAX] int(t)
(* The byte at p < t, a byte value (no check: p < t is the type). *)
fun doc_byte_at{n,t:nat}{p:nat | p < t}(d: !DocOf(n, t), p: int(p)):<!ntm> DocByte
(* The byte at i when i < e and i < t, else none. *)
fun doc_byte_in{n,t:nat}(d: !DocOf(n, t), i: Nat, e: Nat):<1> DocByteRead

(* The parse status of the node table: ParseOk, or the first reason a parse could not complete (the
   node limit, a start position outside the text). doc_clear_nodes resets it; a parse that sees it
   set stops. *)
datatype ParseStatus =
    | ParseOk
    | ParseNodeLimit
    | ParseTextRange

fun is_parse_stopped(status: ParseStatus):<> bool

fun doc_parse_status{n,t:nat}(d: !DocOf(n, t)):<1> ParseStatus
(* Record why the parse stopped (the first reason wins). *)
fun doc_parse_reject{n,t:nat}(d: !DocOf(n, t), reason: ParseStatus):<1> void
fun doc_is_foldable{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> bool
(* The foldable node that starts on the line, or ~1 when there is none. *)
fun doc_line_node_foldable{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: NodeRef
):<1> [r:int | r >= ~1; r < nD1] int(r)
fun doc_compute_foldability{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> void
fun doc_toggle{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: NodeRef):<1> void
fun doc_toggle_deep{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: NodeRef):<1> void
fun doc_toggle_task(d: &Doc >> Doc, i: NodeRef):<1> void
(* The end / body start offset of a foldable node: line starts or the text length, so naturals. *)
fun doc_node_fold_end_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> DocPos
fun doc_node_fold_body_start_at{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> DocPos
(* Unfolds every collapsed fold whose body holds the byte offset off. *)
fun doc_reveal{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: DocPos):<1> void
(* The byte offsets of the folded lines. One past the text is reported by fold_add and folds
   nothing. *)
fun fold_has{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: DocPos):<1> bool
fun fold_add{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: DocPos):<1> void
fun fold_del{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: DocPos):<1> void
fun fold_count{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<> [c:nat] int(c)
(* 1 when the line is hidden by a fold, else 0. *)
fun doc_is_line_hidden{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    line: DocLineCount
):<1> [h:nat | h <= 1] int(h)
(* The number of fold regions of the document. *)
fun doc_region_count{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> Sz
(* The parsed span in bytes (0 before a parse). *)
fun doc_span{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<!ntm> Sz
fun doc_set_span{nD1,tD1:nat}(d: !DocOf(nD1, tD1), v: Sz):<!ntm,!wrt> void
(* Where the last parse started: doc_clear_nodes resets it to 0, a reparse stores its first parsed
   offset; the parse covered [from, from + doc_span). *)
fun doc_span_from{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<> Sz
fun doc_set_span_from{nD1,tD1:nat}(d: !DocOf(nD1, tD1), v: Sz):<!wrt> void
(* The line table after newlen bytes at `at`, all in the text, replaced oldlen bytes. *)
fun lines_apply_edit{n,t:nat}{a,w:nat | a + w <= t}(
    d: !DocOf(n, t),
    at: int(a),
    oldlen: Sz,
    newlen: int(w)
):<1> void
(* The wrap columns of the last layout (100 before the first). *)
fun doc_get_wrap{nD1,tD1:nat}(d: !DocOf(nD1, tD1)):<1> WrapCols
(* The code points in [st, en) (0 for an empty range). *)
fun doc_codepoints{nD1,tD1:nat}{s,e:nat | s <= tD1; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
):<!ntm> [c:nat | c <= e] int(c)
(* The code points of [st, en) of the text: at most its bytes. *)
fun doc_codepoints_span{nD1,tD1:nat}{s,e:nat | s <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e)
):<!ntm> [c:nat | c <= e - s] int(c)
(* The position k code points after st, stopping at en; st itself when k is 0 or en is not after
   it. *)
fun doc_advance_cps{nD1,tD1:nat}{s,e:nat | s <= tD1; e <= tD1}(
    d: !DocOf(nD1, tD1),
    st: int(s),
    en: int(e),
    k: Nat
):<1> [r:nat | s <= r; r <= tD1] int(r)
(* The end of the character at p inside [p, e): a sequence cut by e ends there. *)
fun doc_cp_end{nD1,tD1:nat}{p,e:nat | p < e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
):<!ntm> [r:int | p < r; r <= e] int(r)
(* The character boundary after / before a position of the text, by the data_text UTF-8 kernel
   (the same steps as the code point walks above): a stray continuation byte is one byte and a
   truncated sequence ends where its valid bytes end. At the end of the text the next stays
   there; at 0 the previous stays there. *)
fun doc_cp_next{nD1,tD1,i:nat | i <= tD1}(
    d: !DocOf(nD1, tD1),
    i: int(i)
):<!ntm> [r:nat | i <= r; r <= tD1; i == tD1 || i < r] int(r)
fun doc_cp_prev{nD1,tD1,i:nat | i <= tD1}(
    d: !DocOf(nD1, tD1),
    i: int(i)
):<!ntm> [r:nat | r <= i; r == 0 || r < i] int(r)
(* Pixel geometry of the text column, arithmetic on screen coordinates. The width is at most 850
   (the avail itself below 720); the x is a PxSum (the pane x plus half the slack, negative when the
   pane is left of the screen) and readable_col_w a width that follows a possibly negative avail. *)
fun column_w(avail: Px):<> [w:int | ~PX_MAX <= w; w <= 850] int(w)
fun column_x(pane: Px, avail: Px):<1> PxSum
fun readable_col_w(avail: Px, lh: PxNat):<> Px
fun readable_col_x(pane: Px, avail: Px, lh: PxNat):<1> PxSum

(* The values the document self test reports, one record per line the shell prints
   (core_runtime/selftest.dats), in the order of the lines: the node kinds found in the sample
   Markdown (three lines), the layout, the history, the deletes and the folding model. Each value
   is 1 when its check passed, else 0 (span, y0 and y are measured). *)
typedef CheckPassed = [p:nat | p <= 1] int(p)

typedef DocSelftestKindsA = @{
    gap = CheckPassed,
    h = CheckPassed,
    li = CheckPassed,
    task = CheckPassed,
    code = CheckPassed
}

typedef DocSelftestKindsB = @{
    table = CheckPassed,
    quote = CheckPassed,
    wiki = CheckPassed,
    img = CheckPassed,
    tag = CheckPassed
}

typedef DocSelftestKindsC = @{
    high = CheckPassed,
    math = CheckPassed,
    mathb = CheckPassed,
    fndef = CheckPassed,
    fm = CheckPassed
}

typedef DocSelftestLayout = @{
    span = Sz,
    inc = CheckPassed,
    folded = CheckPassed,
    y0 = [h:nat] int(h),
    y = [h:nat] int(h),
    col = CheckPassed,
    tl = CheckPassed
}

typedef DocSelftestHistory = @{
    undo = CheckPassed,
    redo = CheckPassed,
    wrap = CheckPassed,
    nav = CheckPassed,
    ml_undo = CheckPassed
}

typedef DocSelftestDelete = @{
    mid = CheckPassed,
    tail = CheckPassed,
    utf = CheckPassed,
    twice = CheckPassed
}

typedef DocSelftestFolding = @{
    preserve = CheckPassed,
    leaf = CheckPassed,
    delim = CheckPassed,
    deep = CheckPassed,
    shift = CheckPassed
}

(* passed: 1 when every check passed, else 0. *)
typedef DocSelftest = @{
    passed = CheckPassed,
    kinds_a = DocSelftestKindsA,
    kinds_b = DocSelftestKindsB,
    kinds_c = DocSelftestKindsC,
    layout = DocSelftestLayout,
    history = DocSelftestHistory,
    delete = DocSelftestDelete,
    folding = DocSelftestFolding
}

(* The pure part: the shell prints its lines and adds the note save checks
   (core_runtime/selftest.dats). *)
(* work: the work of the documents the checks made is added to it. *)
fun doc_selftest(work: &PendingWork >> _):<1> DocSelftest
