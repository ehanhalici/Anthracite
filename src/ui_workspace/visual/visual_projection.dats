#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"
#include "foundation/ascii_scan.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef VISUAL_PROJECTION_MAKE_BUFFER_INITIAL_BYTES = 256

staload "airlock.sats"
staload "foundation/work_tally.sats"
staload "flag.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/visual/visual_layout.sats"

(* The reads of a table's missing delimiter row (~1): its first non-blank and its alignment, both
   rejected as negative positions and noted (newest first) for the shell to log. *)
fn delim_missing(notes: &WorkReports >> WorkReports):<!wrt> void = let
    val held = notes
    val () = notes := WorkReportsCons(ReportNegativePosition("plain_first", ~1), held)
    val held = notes
in
    notes := WorkReportsCons(ReportNegativePosition("delim_align", ~1), held)
end

(* A position parsed once against an end e already parsed in the text: found => at <= e. *)
fn pos_within{e:nat}(e: int(e), x: DocPos):<> TextIxRead(e + 1) =
    if x <= e then
        @{found = true, at = x}
    else
        @{found = false, at = 0}

(* A stored position (a node start or end) parsed once against the text of t bytes: found =>
   at <= t (an end may be the end of the text). The scans below
   run on parsed positions only and read the text with no further test. A range that ends past
   the text reads no byte of it: every scan over such a range finds nothing (the byte reads all
   failed before), so the callers give the empty answer for it directly. *)
fn text_pos{n,t:nat}(d: !DocOf(n, t), x: DocPos):<!ntm> TextIxRead(t + 1) =
    pos_within(doc_text_len(d), x)

(* Mask values beyond hide (0) and keep (1): a bullet (2), the first letter of a
   callout type as a capital (3), two spaces of nesting indent (4), a table's
   vertical rule (5). *)
macdef MASK_BULLET = 2
macdef MASK_CAPITAL = 3
macdef MASK_INDENT = 4
macdef MASK_RULE = 5
macdef MASK_DOT = 6
macdef MASK_SUP = 7
macdef MASK_SUB = 8

(* What the mask says of a byte: hide, keep or one of the marks above. *)
typedef MaskCode = [m:nat | m <= 8] int(m)

(* A pad entry holds the count of spaces (or of "─" when PAD_DASH is added)
   emitted before its byte; a count past PAD_MAX is cut to it. *)
macdef PAD_MAX = 120

stadef PAD_MAX_S = 120

macdef PAD_DASH = 128

(* A pad entry as it is stored: at most a byte. No cell is wider than its column (the column is
   the widest of its cells), so none is negative; the arithmetic of the gaps does not prove it. *)
typedef PadEntry = [v:int | ~SZ_MAX <= v; v < 256] int(v)

(* The byte the pad keeps of an entry: its low eight bits, as any int is stored in a byte. *)
fn pad_byte(v: PadEntry):<> ByteValue = byte_nat(byte_of_int(v))

(* mask[i, i + left) = v; the entry proves i + left <= capacity (bufn_reserve
   states it as a static index, a no-op while the mask covers the document). *)
fun span_fill{c,n,i:nat | i + n <= c; c <= SZ_MAX} .<n>. (
    left: int(n),
    mask: !BufN(c),
    i: int(i),
    v: MaskCode
):<!wrt> void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(mask, i, v)
    in
        span_fill(left - 1, mask, i + 1, v)
    end

fn span_fill_in{c,a,b:nat}(
    mask: &BufN(c) >> BufN(c2),
    a: int(a),
    b: int(b),
    v: MaskCode
):<1> #[c2:nat] void = let
    val () = bufn_reserve(mask, b)
in
    if a > b then () else span_fill(b - a, mask, a, v)
end

fn mask_fill_at{a,b:nat}(mask: &Buf >> _, a: int(a), b: int(b), v: MaskCode):<1> void = let
    val () = buf_index_var(mask)
    val () = span_fill_in(mask, a, b, v)
in
    buf_unindex_var(mask)
end

(* A parsed position (at most the text length, a size). *)
fn mask_at_k{k:nat | k <= SZ_MAX}(mask: &Buf >> _, k: int(k)):<1> DocByte = let
    val () = buf_index_var(mask)
    val () = bufn_reserve(mask, k + 1)
    val v = bufn_get(mask, k)
    val () = buf_unindex_var(mask)
in
    v
end

fn pad_set_k{k:nat | k <= SZ_MAX}(pad: &Buf >> _, k: int(k), v: PadEntry):<1> void = let
    val () = buf_index_var(pad)
    val () = bufn_reserve(pad, k + 1)
    val () = bufn_set(pad, k, pad_byte(v))
    val () = buf_unindex_var(pad)
in
end

(* A position of a rejected cell range (any natural). Past SZ_MAX the reserve ends the process,
   as the reserve of k + 1 did before; below it the pad is set at k. *)
fn pad_set_any{k:nat}(pad: &Buf >> _, k: int(k), v: PadEntry):<1> void =
    if k < SZ_MAX_VALUE then
        pad_set_k(pad, k, v)
    else let
        val () = buf_index_var(pad)
        val () = bufn_reserve(pad, SZ_MAX_VALUE + 1)
        val () = bufn_set(pad, k, pad_byte(v))
        val () = buf_unindex_var(pad)
    in
    end

(* A column's width: the shown codepoints of a cell, at most the text length. *)
typedef CellWidth = [w:nat | w <= SZ_MAX] int(w)

fn widths_get{nc:nat}{l:addr}(
    nc: int(nc),
    widths: !arrayptr(CellWidth, l, nc),
    col: NodeAux
):<> CellWidth =
    if col < nc then
        arrayptr_get_at<CellWidth>(widths, i2sz(col))
    else
        0

fn widths_set{nc:nat}{l:addr}(
    nc: int(nc),
    widths: !arrayptr(CellWidth, l, nc),
    col: NodeAux,
    v: CellWidth
):<!wrt> void =
    if col < nc then
        arrayptr_set_at<CellWidth>(widths, i2sz(col), v)
    else
        ()

(* A byte the cell draws: kept by the mask and not a blank. *)
fn cell_shows{n,t:nat}{p:nat | p < t}(d: !DocOf(n, t), mask: &Buf >> _, p: int(p)):<1> bool = let
    prval () = doc_bounds(d)
in
    if mask_at_k(mask, p) = 0 then
        false
    else
        not(is_space_tab(doc_byte_at(d, p)))
end

fun cell_first{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) = let
    prval () = doc_bounds(d)
in
    if p < e then (
        if cell_shows(d, mask, p) then
            p
        else
            cell_first(d, mask, p + 1, e)
    ) else
        p
end

fun cell_last{n,t:nat}{a,e:nat | a <= e; e <= t} .<e-a>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    a: int(a),
    e: int(e)
):<1> [q:nat | a <= q; q <= e] int(q) =
    if e > a then (
        if cell_shows(d, mask, e - 1) then
            e
        else
            cell_last(d, mask, a, e - 1)
    ) else
        e

(* The codepoints the mask keeps in [p, e): UTF-8 continuation bytes are not counted. acc counts
   the bytes before p that were kept, so acc <= p. *)
fun shown_cps{n,t:nat}{p,e,c:nat | p <= e; e <= t; c <= p} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p: int(p),
    e: int(e),
    acc: int(c)
):<1> [r:nat | r <= e] int(r) = let
    prval () = doc_bounds(d)
in
    if p < e then let
        val kept = mask_at_k(mask, p) <> 0
        val b = doc_byte_at(d, p)
        val one = (
            if kept andalso (b < 128 orelse b >= 192) then
                1
            else
                0
        ): [o:nat | o <= 1] int(o)
    in
        shown_cps(d, mask, p + 1, e, acc + one)
    end else
        acc
end

(* The trimmed content [a, b) of the cell [s, e): blanks and hidden markup at either end are
   outside it; its shown codepoints are the cell's width. *)
fn cell_width_at{n,t:nat}{s,e:nat | s <= e; e <= t}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    s: int(s),
    e: int(e)
):<1> CellWidth = let
    prval () = doc_bounds(d)
    val a = cell_first(d, mask, s, e)
    val b = cell_last(d, mask, a, e)
in
    shown_cps(d, mask, a, b, 0)
end

(* A cell range [cs, ce) (node positions, natural) that is not cs <= ce <= t has no content. *)
fn cell_width{n,t:nat}(d: !DocOf(n, t), mask: &Buf >> _, cs: DocPos, ce: DocPos):<1> CellWidth =
    case+ text_pos(d, ce) of
    | @{found = true, at = e} => (
            case+ pos_within(e, cs) of
            | @{found = true, at = s} => cell_width_at(d, mask, s, e)
            | @{found = false, at = _} => 0
        )
    | @{found = false, at = _} => 0

(* The end of the segment from p: the next pipe, or e. *)
fun seg_end{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) = let
    prval () = doc_bounds(d)
in
    if p < e then (
        if doc_byte_at(d, p) = CHAR_PIPE then
            p
        else
            seg_end(d, p + 1, e)
    ) else
        p
end

fun plain_first{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
):<1> [q:nat | p <= q; q <= e] int(q) = let
    prval () = doc_bounds(d)
in
    if p >= e then
        p
    else if is_space_tab(doc_byte_at(d, p)) then
        plain_first(d, p + 1, e)
    else
        p
end

fun plain_last{n,t:nat}{a,e:nat | a <= e; e <= t} .<e-a>. (
    d: !DocOf(n, t),
    a: int(a),
    e: int(e)
):<1> [q:nat | a <= q; q <= e] int(q) =
    if e <= a then
        e
    else if is_space_tab(doc_byte_at(d, e - 1)) then
        plain_last(d, a, e - 1)
    else
        e

(* How the cells of a column are set in it. *)
datatype ColumnAlign =
      AlignLeft
    | AlignCentre
    | AlignRight

(* The alignment of column col from the delimiter row segments of [p, e): "--:" right, ":-:"
   centre, else left. seg segments start at or before p. *)
fun delim_align_at{n,t:nat}{p,e:nat | p <= e; e <= t}{g:nat | g <= p} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    seg: int(g),
    col: NodeAux
):<1> ColumnAlign = let
    prval () = doc_bounds(d)
    val q = seg_end(d, p, e)
in
    if seg = col then let
        val a = plain_first(d, p, q)
        val z = plain_last(d, a, q)
    in
        if a < z then let
            val lc = doc_byte_at(d, a) = CHAR_COLON
            val rc = doc_byte_at(d, z - 1) = CHAR_COLON
        in
            if lc andalso rc then
                AlignCentre()
            else if rc then
                AlignRight()
            else
                AlignLeft()
        end else
            AlignLeft()
    end else if q < e then
        delim_align_at(d, q + 1, e, seg + 1, col)
    else
        AlignLeft()
end

(* The delimiter row [a, e) from its first non-blank a starts after its leading pipe, if it
   has one. *)
fn delim_body{n,t:nat}{a,e:nat | a <= e; e <= t}(
    d: !DocOf(n, t),
    a: int(a),
    e: int(e)
):<1> [b:nat | a <= b; b <= e] int(b) = let
    prval () = doc_bounds(d)
in
    if a >= e then
        a
    else if doc_byte_at(d, a) = CHAR_PIPE then
        a + 1
    else
        a
end

(* A delimiter row [s, e) (node positions, natural) that is not s <= e <= t reads no segment. *)
fn delim_align{n,t:nat}(d: !DocOf(n, t), s: DocPos, e: DocPos, col: NodeAux):<1> ColumnAlign =
    case+ text_pos(d, e) of
    | @{found = true, at = q} => (
            case+ pos_within(q, s) of
            | @{found = true, at = p} =>
                delim_align_at(d, delim_body(d, plain_first(d, p, q), q), q, 0, col)
            | @{found = false, at = _} => AlignLeft()
        )
    | @{found = false, at = _} => AlignLeft()

fn cell_in_raw{n,t:nat}(d: !DocOf(n, t), key: &VisualKey, st: DocPos):<1> bool = let
    val line = doc_line_of(d, st)
in
    line >= key.rawStart andalso line <= key.rawFinish
end

(* A node link inside the table of n nodes: the link, or ~1 for no node or a link past the table. *)
fn node_in{n:nat}(n: int(n), link: NodeRef):<1> [r:int | ~1 <= r; r < n] int(r) =
    if link < n then link else ~1

(* The next sibling of node c, ~1 at the end of the chain. doc_node_add links a node only after
   its previous sibling, so a next sibling lies after its node: the nodes left (n - c) measure
   every walk along a chain, and a link that does not move forward ends the chain, as a link
   past the table does. *)
fn sibling_after{n,t:nat}{c:nat | c < n}(
    d: !DocOf(n, t),
    n: int(n),
    c: int(c)
):<1> [r:int | r == ~1 || (c < r && r < n)] int(r) = let
    val s = doc_node_next_sib_at(d, c)
in
    if s <= c then ~1 else if s < n then s else ~1
end

(* One cell: its width counts toward the column. Rows on a raw line are left out. *)
fun cell_width_row{n,t:nat}{c:nat | c < n}{nc:nat}{l:addr} .<n-c>. (
    d: !DocOf(n, t),
    n: int(n),
    mask: &Buf >> _,
    nc: int(nc),
    widths: !arrayptr(CellWidth, l, nc),
    ci: int(c)
):<1> void = let
    val () = (
        if not(is_kind(doc_node_kind_at(d, ci), KTableCell)) then
            ()
        else let
            val w = cell_width(d, mask, doc_node_start_at(d, ci), doc_node_end_at(d, ci))
            val col = doc_node_aux_at(d, ci)
        in
            if w > widths_get(nc, widths, col) then
                widths_set(nc, widths, col, w)
            else
                ()
        end
    )
    val next = sibling_after(d, n, ci)
in
    if next >= 0 then
        cell_width_row(d, n, mask, nc, widths, next)
    else
        ()
end

(* The cells of a row from cell node c on, counted onto acc: at most the nodes before c, so the
   count of a row never passes the node table. A cell's column is its place among the cells of
   its row (the parser numbers them so), so a row of k cells holds the columns 0 .. k - 1. *)
fun row_cols{n,t:nat | n <= DOC_NODE_MAX}{c:nat | c < n}{a:nat | a <= c} .<n-c>. (
    d: !DocOf(n, t),
    n: int(n),
    ci: int(c),
    acc: int(a)
):<1> [k:nat | k <= n] int(k) = let
    val next = sibling_after(d, n, ci)
in
    if next < 0 then (
        if is_kind(doc_node_kind_at(d, ci), KTableCell) then
            acc + 1
        else
            acc
    ) else if is_kind(doc_node_kind_at(d, ci), KTableCell) then
        row_cols(d, n, next, acc + 1)
    else
        row_cols(d, n, next, acc)
end

(* The larger of two counts: one of them. *)
fn wider{a,b:nat}(x: int(a), y: int(b)):<> [k:nat | k == a || k == b] int(k) =
    if x > y then x else y

(* The columns of a table from row r on: the most cells any row holds (rows on a raw line count
   too, a wider array than their width pass needs). The width array is made for this count, so
   no column of any size is left without its width. *)
fun table_cols{n,t:nat | n <= DOC_NODE_MAX}{r:nat | r < n}{m:nat | m <= n} .<n-r>. (
    d: !DocOf(n, t),
    n: int(n),
    ri: int(r),
    most: int(m)
):<1> [k:nat | k <= n] int(k) = let
    val first = node_in(n, doc_node_first_child_at(d, ri))
    val next = sibling_after(d, n, ri)
in
    if first < 0 then (
        if next >= 0 then
            table_cols(d, n, next, most)
        else
            most
    ) else if next >= 0 then
        table_cols(d, n, next, wider(row_cols(d, n, first, 0), most))
    else
        wider(row_cols(d, n, first, 0), most)
end

fun table_widths{n,t:nat}{r:nat | r < n}{nc:nat}{l:addr} .<n-r>. (
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    nc: int(nc),
    widths: !arrayptr(CellWidth, l, nc),
    ri: int(r)
):<1> void = let
    val () = (
        if not(is_kind(doc_node_kind_at(d, ri), KTableRow)
            andalso not(cell_in_raw(d, key, doc_node_start_at(d, ri))))
        then
            ()
        else let
            val first = node_in(n, doc_node_first_child_at(d, ri))
        in
            if first >= 0 then
                cell_width_row(d, n, mask, nc, widths, first)
            else
                ()
        end
    )
    val next = sibling_after(d, n, ri)
in
    if next >= 0 then
        table_widths(d, n, key, mask, nc, widths, next)
    else
        ()
end

(* Half of a gap, truncated toward zero as the C division: a natural gap halves to a natural at
   most itself, a negative one (a cell wider than its column) is the negation of that. *)
fn half_gap{g:int | ~SZ_MAX <= g; g <= SZ_MAX}(
    gap: int(g)
):<> [h:int | (0 <= h && h <= g) || (g <= h && h <= 0)] int(h) =
    if gap >= 0 then
        quotient(gap, 2)
    else
        ~quotient(~gap, 2)

(* The space before a cell's content or after it: a blank and a share of the column's slack. *)
typedef CellGap = [g:int | ~SZ_MAX < g; g <= SZ_MAX + 1] int(g)

(* The space before the content and the space after it: one blank gap each side
   plus the alignment share of the column's slack. *)
fn cell_gaps{g:int | ~SZ_MAX <= g; g <= SZ_MAX}(
    gap: int(g),
    align: ColumnAlign
):<> @(CellGap, CellGap) =
    case+ align of
    | AlignRight() => @(1 + gap, 1)
    | AlignCentre() => let
            val half = half_gap(gap)
        in
            @(1 + half, 1 + (gap - half))
        end
    | AlignLeft() => @(1, 1 + gap)

fn cap_pad{x:int}(
    x: int(x)
):<> [r:int | (r == x && x < PAD_MAX_S) || (r == PAD_MAX_S && x >= PAD_MAX_S)] int(r) =
    if x < PAD_MAX then x else PAD_MAX

(* The alignment of column col from the delimiter row node, or for a table without one (~1)
   what reading the row [~1, ~1) gave: both of its reads noted as rejected, left alignment. *)
fn column_align{n,t:nat}{r:int | ~1 <= r; r < n}(
    notes: &WorkReports >> WorkReports,
    d: !DocOf(n, t),
    delim: int(r),
    col: NodeAux
):<1> ColumnAlign =
    if delim >= 0 then
        delim_align(d, doc_node_start_at(d, delim), doc_node_end_at(d, delim), col)
    else let
        val () = delim_missing(notes)
    in
        AlignLeft()
    end

(* What column_align notes for the delimiter row, without the alignment. *)
fn column_reports{r:int | ~1 <= r}(notes: &WorkReports >> WorkReports, delim: int(r)):<!wrt> void =
    if delim >= 0 then () else delim_missing(notes)

(* A cell [s, e) of the text in a column of width cw: its content gets its gap and alignment pad,
   the blanks and hidden markup around it are hidden. The pad of an empty content is the whole
   column, cw + 2 (left + right + w with w = 0: cell_gaps gives left + right = cw - w + 2). *)
fn pad_cell_at{n,t:nat}{s,e:nat | s <= e; e <= t}{r:int | ~1 <= r; r < n}(
    notes: &WorkReports >> WorkReports,
    d: !DocOf(n, t),
    mask: &Buf >> _,
    pad: &Buf >> _,
    delim: int(r),
    col: NodeAux,
    cw: CellWidth,
    s: int(s),
    e: int(e)
):<1> void = let
    prval () = doc_bounds(d)
    val a = cell_first(d, mask, s, e)
    val b = cell_last(d, mask, a, e)
    val w = shown_cps(d, mask, a, b, 0)
    val align = column_align(notes, d, delim, col)
    val @(left, right) = cell_gaps(cw - w, align)
    val () = if s < a then mask_fill_at(mask, s, a, 0) else ()
    val () = if b < e then mask_fill_at(mask, b, e, 0) else ()
in
    if a < b then (
        pad_set_k(pad, a, cap_pad(left));
        pad_set_k(pad, e, cap_pad(right))
    ) else
        pad_set_k(pad, e, cap_pad(cw + 2))
end

(* A cell range [cs, ce) outside the text: its content is empty at ce, the markup before it is
   hidden, and the whole column pads at ce. *)
fn pad_cell_rejected{r:int | ~1 <= r}(
    notes: &WorkReports >> WorkReports,
    mask: &Buf >> _,
    pad: &Buf >> _,
    delim: int(r),
    cw: CellWidth,
    cs: DocPos,
    ce: DocPos
):<1> void = let
    val () = column_reports(notes, delim)
    val () =
        if cs < ce then
            mask_fill_at(mask, cs, ce, 0)
        else
            ()
in
    pad_set_any(pad, ce, cap_pad(cw + 2))
end

fn pad_cell{n,t:nat}{r:int | ~1 <= r; r < n}(
    notes: &WorkReports >> WorkReports,
    d: !DocOf(n, t),
    mask: &Buf >> _,
    pad: &Buf >> _,
    delim: int(r),
    col: NodeAux,
    cw: CellWidth,
    cs: DocPos,
    ce: DocPos
):<1> void =
    case+ text_pos(d, ce) of
    | @{found = true, at = e} => (
            case+ pos_within(e, cs) of
            | @{found = true, at = s} => pad_cell_at(notes, d, mask, pad, delim, col, cw, s, e)
            | @{found = false, at = _} => pad_cell_rejected(notes, mask, pad, delim, cw, cs, ce)
        )
    | @{found = false, at = _} => pad_cell_rejected(notes, mask, pad, delim, cw, cs, ce)

fun pad_cells{n,t:nat}{c:nat | c < n}{r:int | ~1 <= r; r < n}{nc:nat}{l:addr} .<n-c>. (
    notes: &WorkReports >> WorkReports,
    d: !DocOf(n, t),
    n: int(n),
    mask: &Buf >> _,
    pad: &Buf >> _,
    nc: int(nc),
    widths: !arrayptr(CellWidth, l, nc),
    delim: int(r),
    ci: int(c)
):<1> void = let
    val () = (
        if not(is_kind(doc_node_kind_at(d, ci), KTableCell)) then
            ()
        else let
            val col = doc_node_aux_at(d, ci)
            val cw = widths_get(nc, widths, col)
        in
            if cw > 0 then
                pad_cell(
                    notes,
                    d,
                    mask,
                    pad,
                    delim,
                    col,
                    cw,
                    doc_node_start_at(d, ci),
                    doc_node_end_at(d, ci)
                )
            else
                ()
        end
    )
    val next = sibling_after(d, n, ci)
in
    if next >= 0 then
        pad_cells(notes, d, n, mask, pad, nc, widths, delim, next)
    else
        ()
end

(* A row: each cell's content gets its gap and alignment pad. *)
fun pad_rows{n,t:nat}{c:nat | c < n}{r:int | ~1 <= r; r < n}{nc:nat}{l:addr} .<n-c>. (
    notes: &WorkReports >> WorkReports,
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    pad: &Buf >> _,
    nc: int(nc),
    widths: !arrayptr(CellWidth, l, nc),
    delim: int(r),
    ri: int(c)
):<1> void = let
    val () = (
        if not(is_kind(doc_node_kind_at(d, ri), KTableRow)
            andalso not(cell_in_raw(d, key, doc_node_start_at(d, ri))))
        then
            ()
        else let
            val first = node_in(n, doc_node_first_child_at(d, ri))
        in
            if first >= 0 then
                pad_cells(notes, d, n, mask, pad, nc, widths, delim, first)
            else
                ()
        end
    )
    val next = sibling_after(d, n, ri)
in
    if next >= 0 then
        pad_rows(notes, d, n, key, mask, pad, nc, widths, delim, next)
    else
        ()
end

(* The delimiter row draws as a rule: its pipes are vertical rules and each
   segment end carries dashes as wide as its column. seg segments start at or before p. *)
fun delim_segments{n,t:nat}{p,e:nat | p <= e; e <= t}{g:nat | g <= p}{nc:nat}{l:addr} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    pad: &Buf >> _,
    nc: int(nc),
    widths: !arrayptr(CellWidth, l, nc),
    p: int(p),
    e: int(e),
    seg: int(g)
):<1> void = let
    prval () = doc_bounds(d)
    val q = seg_end(d, p, e)
    val cw = widths_get(nc, widths, seg)
    val () =
        if cw > 0 then
            pad_set_k(pad, q, PAD_DASH + cap_pad(cw + 2))
        else
            ()
in
    if q < e then let
        val () = mask_fill_at(mask, q, q + 1, MASK_RULE)
    in
        delim_segments(d, mask, pad, nc, widths, q + 1, e, seg + 1)
    end else
        ()
end

(* A delimiter row [s, e) (node positions, natural) outside the text draws nothing. *)
fn pad_delim{n,t:nat}{nc:nat}{l:addr}(
    d: !DocOf(n, t),
    key: &VisualKey,
    mask: &Buf >> _,
    pad: &Buf >> _,
    nc: int(nc),
    widths: !arrayptr(CellWidth, l, nc),
    s: DocPos,
    e: DocPos
):<1> void =
    if cell_in_raw(d, key, s) then
        ()
    else
        case+ text_pos(d, e) of
        | @{found = true, at = q} => (
                case+ pos_within(q, s) of
                | @{found = true, at = p} => let
                        val a = plain_first(d, p, q)
                        val b = delim_body(d, a, q)
                        val () =
                            if a < b then
                                mask_fill_at(mask, a, b, MASK_RULE)
                            else
                                ()
                    in
                        delim_segments(d, mask, pad, nc, widths, b, q, 0)
                    end
                | @{found = false, at = _} => ()
            )
        | @{found = false, at = _} => ()

(* The delimiter row among the children of a table, from child c on; ~1 when there is none. *)
fun find_delim{n,t:nat}{c:nat | c < n} .<n-c>. (
    d: !DocOf(n, t),
    n: int(n),
    ci: int(c)
):<1> [r:int | ~1 <= r; r < n] int(r) =
    if is_kind(doc_node_kind_at(d, ci), KTableDelim) then
        ci
    else let
        val next = sibling_after(d, n, ci)
    in
        if next >= 0 then find_delim(d, n, next) else ~1
    end

fn pad_table{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i < n}(
    notes: &WorkReports >> WorkReports,
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    pad: &Buf >> _,
    i: int(i)
):<1> void = let
    val first = node_in(n, doc_node_first_child_at(d, i))
in
    if first < 0 then
        ()
    else let
        val nc = table_cols(d, n, first, 0)
        val [lw:addr] widths = mem_array_make_elt<CellWidth>(i2sz(nc), 0)
        val delim = find_delim(d, n, first)
        val () = table_widths(d, n, key, mask, nc, widths, first)
        val () = pad_rows(notes, d, n, key, mask, pad, nc, widths, delim, first)
        val () =
            if delim >= 0 then
                pad_delim(
                    d,
                    key,
                    mask,
                    pad,
                    nc,
                    widths,
                    doc_node_start_at(d, delim),
                    doc_node_end_at(d, delim)
                )
            else
                ()
    in
        mem_array_free<CellWidth>(widths, i2sz(nc))
    end
end

fun table_pads{n,t:nat}{i:nat | i <= n} .<n-i>. (
    notes: &WorkReports >> WorkReports,
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    pad: &Buf >> _,
    i: int(i)
):<1> void =
    if i >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val () =
            if is_kind(doc_node_kind_at(d, i), KTable) then
                pad_table(notes, d, n, key, mask, pad, i)
            else
                ()
    in
        table_pads(notes, d, n, key, mask, pad, i + 1)
    end

(* The node under the parent link of node i, or none (~1). *)
fn parent_of{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> NodeIxRead(n) = let
    val p = doc_node_parent_at(d, i)
in
    if p >= 0 then
        @{found = true, at = p}
    else
        @{found = false, at = 0}
end

fn parent_kind_of{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> NodeKind = (
    case+ parent_of(d, i) of
    | @{found = false, at = _} => KNone
    | @{found = true, at = p} => doc_node_kind_at(d, p)
)

(* The list marker of an item: KMark directly under KLi. *)
fn list_mark_item{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> NodeIxRead(n) =
    if is_kind(doc_node_kind_at(d, i), KMark) then (
        case+ parent_of(d, i) of
        | @{found = false, at = _} => @{found = false, at = 0}
        | @{found = true, at = p} =>
            if is_kind(doc_node_kind_at(d, p), KLi) then
                @{found = true, at = p}
            else
                @{found = false, at = 0}
    ) else
        @{found = false, at = 0}

fn in_ordered_list{n,t:nat}{li:nat | li < n}(d: !DocOf(n, t), li: int(li)):<1> bool =
    case+ parent_of(d, li) of
    | @{found = false, at = _} => false
    | @{found = true, at = list} => is_kind(doc_node_kind_at(d, list), KOl)

(* "- " of a bullet item without a task box: read mode draws it as "• ". *)
fn is_bullet_mark{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> bool =
    case+ list_mark_item(d, i) of
    | @{found = false, at = _} => false
    | @{found = true, at = li} =>
        not(in_ordered_list(d, li)) andalso doc_find_child(d, li, KTask) < 0

(* "12. " of an ordered item: read mode keeps the number as written. *)
fn is_ordered_mark{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)):<1> bool =
    case+ list_mark_item(d, i) of
    | @{found = false, at = _} => false
    | @{found = true, at = li} => in_ordered_list(d, li)

(* k / p_k: the kind of the node and of its parent (parent_kind_of), read once per node. *)
fn is_table_pipe_mark(k: NodeKind, p_k: NodeKind):<1> bool =
    is_kind(k, KMark) andalso is_kind(p_k, KTableRow)

fn hidden_markup{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    k: NodeKind,
    p_k: NodeKind
):<1> bool = let
    val h_mark =
        is_kind(k, KMark)
            andalso not(is_bullet_mark(d, i))
            andalso not(is_ordered_mark(d, i))
            andalso not(is_table_pipe_mark(k, p_k))
in
    h_mark
        orelse is_kind(k, KLinkDest)
        orelse is_kind(k, KLinkTitle)
        orelse is_kind(k, KTableDelim)
        orelse is_kind(p_k, KMathb)
        orelse anth_bit(doc_node_flags_at(d, i), FL_READ_HIDDEN) <> 0
end

(* A quote or callout inside another one is indented: every marker after the
   first in [p, e) draws as two spaces. seen markers lie before p. *)
fun indent_markers{n,t:nat}{p,e:nat | p <= e; e <= t}{k:nat | k <= p} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p: int(p),
    e: int(e),
    seen: int(k)
):<1> void = let
    prval () = doc_bounds(d)
in
    if p < e then (
        if doc_byte_at(d, p) = CHAR_GT then let
            val () =
                if seen > 0 then
                    mask_fill_at(mask, p, p + 1, MASK_INDENT)
                else
                    ()
        in
            indent_markers(d, mask, p + 1, e, seen + 1)
        end else
            indent_markers(d, mask, p + 1, e, seen)
    ) else
        ()
end

(* p_k: the parent's kind; line: the line of the start s. *)
fn callout_prefix_at{n,t:nat}{s:nat | s <= t}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p_k: NodeKind,
    s: int(s),
    line: DocLine
):<1> void =
    if is_kind(p_k, KCallout) then let
        val ls = doc_line_start(d, line)
    in (* a line start is a natural number (doc_line_start) *)
        if s > ls then let
            val () = mask_fill_at(mask, ls, s, 0)
        in
            indent_markers(d, mask, ls, s, 0)
        end else
            ()
    end else
        ()

(* A start past the text: the line's prefix up to it is hidden, and its markers, past the text
   too, are no byte of it. *)
fn callout_prefix_past{n,t:nat}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p_k: NodeKind,
    st: DocPos,
    line: DocLine
):<1> void =
    if not(is_kind(p_k, KCallout)) then
        ()
    else let
        val ls = doc_line_start(d, line)
    in
        if st > ls then
            mask_fill_at(mask, ls, st, 0)
        else
            ()
    end

(* Digits inside sub / sup text (and a footnote marker) are drawn as the subscript /
   superscript digit glyphs: MASK_SUP / MASK_SUB. *)
fn mask_fill_script{n,t:nat}{i:nat | i < n}{s,e:nat}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    i: int(i),
    st: int(s),
    en: int(e)
):<1> void = let
    val sty = ast_style(d, i)
in
    if anth_bit(sty, STYLE_SUP) <> 0 then
        mask_fill_at(mask, st, en, MASK_SUP)
    else if anth_bit(sty, STYLE_SUB) <> 0 then
        mask_fill_at(mask, st, en, MASK_SUB)
    else
        ()
end

(* A front matter list item "- x" reads as " x": the dash is hidden.
   at_start says the scan is at the start of a line (only blanks so far). *)
fun hide_yaml_dashes{n,t:nat}{p,e:nat | p <= e; e <= t} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p: int(p),
    e: int(e),
    at_start: bool
):<1> void = let
    prval () = doc_bounds(d)
in
    if p < e then let
        val b = doc_byte_at(d, p)
    in
        if b = CHAR_LF then
            hide_yaml_dashes(d, mask, p + 1, e, true)
        else if at_start andalso is_space_tab(b) then
            hide_yaml_dashes(d, mask, p + 1, e, true)
        else if at_start
            andalso b = CHAR_MINUS
            andalso (
                if p + 1 < e then
                    is_space_tab(doc_byte_at(d, p + 1))
                else
                    false
            )
        then let
            val () = mask_fill_at(mask, p, p + 1, 0)
        in
            hide_yaml_dashes(d, mask, p + 1, e, false)
        end else
            hide_yaml_dashes(d, mask, p + 1, e, false)
    end else
        ()
end

(* The front matter [s, en): an end past the text reads no byte. *)
fn hide_yaml_from{n,t:nat}{s:nat | s <= t}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    s: int(s),
    en: DocPos
):<1> void =
    case+ text_pos(d, en) of
    | @{found = true, at = q} =>
        if s <= q then
            hide_yaml_dashes(d, mask, s, q, true)
        else
            ()
    | @{found = false, at = _} => ()

(* "[^1]:" at [s, en) reads as "1.": a mark of at most three bytes stays. *)
fn footnote_mark{s:nat | s <= SZ_MAX}(mask: &Buf >> _, s: int(s), en: DocPos):<1> void =
    if s + 3 < en then let
        val () = mask_fill_at(mask, s, s + 2, 0)
        val () = mask_fill_at(mask, en - 2, en - 1, 0)
    in
        mask_fill_at(mask, en - 1, en, MASK_DOT)
    end else
        ()

(* The node's markup from its start s in the text (en is its end). *)
fn preview_node_at{n,t:nat}{i:nat | i < n}{s:nat | s <= t}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    i: int(i),
    k: NodeKind,
    p_k: NodeKind,
    s: int(s),
    en: DocPos
):<1> void = let
    prval () = doc_bounds(d)
in
    if hidden_markup(d, i, k, p_k) andalso s < en then
        mask_fill_at(mask, s, en, 0)
    else if is_kind(k, KMark) andalso is_bullet_mark(d, i) andalso s < en then
        mask_fill_at(mask, s, s + 1, MASK_BULLET)
    else if is_kind(k, KTask) andalso s + 3 < en then let
        (* "[x]" leaves two cells (the box is drawn over them); the space after it stays. *)
        val () = mask_fill_at(mask, s, s + 1, MASK_INDENT)
    in
        mask_fill_at(mask, s + 1, s + 3, 0)
    end else if is_kind(k, KEscape) andalso s < en then
        mask_fill_at(mask, s, s + 1, 0)
    else if is_kind(k, KRaw) andalso is_kind(p_k, KFm) andalso s < en then
        hide_yaml_from(d, mask, s, en)
    else if is_kind(k, KFn) andalso is_kind(p_k, KFndef) then
        footnote_mark(mask, s, en)
    else if is_table_pipe_mark(k, p_k) andalso s < en then
        mask_fill_at(mask, s, s + 1, MASK_RULE)
    else if is_kind(k, KInfo) andalso is_kind(p_k, KCalloutHead) andalso s < en then
        mask_fill_at(mask, s, s + 1, MASK_CAPITAL)
    else if (is_kind(k, KText) orelse is_kind(k, KRaw)) andalso s < en then
        mask_fill_script(d, mask, i, s, en)
    else if not(is_kind(k, KQuote)) then
        ()
    else let
        val cs = doc_node_cstart_at(d, i)
        val () =
            if cs > s then
                mask_fill_at(mask, s, cs, 0)
            else
                ()
        val nested = is_kind(p_k, KQuote) orelse is_kind(p_k, KCallout)
    in
        if nested andalso cs > s then
            mask_fill_at(mask, s, s + 1, MASK_INDENT)
        else
            ()
    end
end

(* The start st is parsed once: every mark needs it in the text. One past the text
   marks only bytes past it, which no projection reads, but for the callout prefix before it. *)
fn apply_preview_node_mask{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    i: int(i),
    st: DocPos,
    en: DocPos,
    line: DocLine
):<1> void = let
    val k = doc_node_kind_at(d, i)
    val p_k = parent_kind_of(d, i)
in
    case+ text_pos(d, st) of
    | @{found = true, at = s} => let
            val () = callout_prefix_at(d, mask, p_k, s, line)
        in
            preview_node_at(d, mask, i, k, p_k, s, en)
        end
    | @{found = false, at = _} => callout_prefix_past(d, mask, p_k, st, line)
end

(* line: the line of the node start (the cursor of `nodes`). *)
fn apply_node_mask{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    key: &VisualKey,
    mask: &Buf >> _,
    i: int(i),
    line: DocLine
):<1> void = let
    val st = doc_node_start_at(d, i)
    val en = doc_node_end_at(d, i)
    val l_hid = doc_is_line_hidden(d, line)
    val is_raw = line >= key.rawStart andalso line <= key.rawFinish
in
    if l_hid = 1 orelse is_on(doc_node_hidden_at(d, i)) then (
        if st < en then
            mask_fill_at(mask, st, en, 0)
        else
            ()
    ) else if not(is_raw) then
        apply_preview_node_mask(d, mask, i, st, en, line)
    else
        ()
end

(* line: the line of the previous node start; node starts do not fall, so a forward cursor
   finds each start's line (doc_line_from). *)
fun nodes{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    i: int(i),
    line: DocLine
):<1> void =
    if i >= n then
        ()
    else let
        prval () = doc_bounds(d)
        val here = doc_line_from(d, line, doc_node_start_at(d, i))
        val () = apply_node_mask(d, key, mask, i, here)
    in
        nodes(d, n, key, mask, i + 1, here)
    end

(* The text being written is an indexed Buf: its capacity c is a size. *)
(* U+2022 as UTF-8 at text[a, a + 3). *)
fn emit_bullet{c,a:nat | a + 3 <= c; c <= SZ_MAX}(
    text: !BufN(c),
    at: int(a)
):<!wrt> int(a + 3) = let
    val () = bufn_set(text, at, 226)
    val () = bufn_set(text, at + 1, 128)
    val () = bufn_set(text, at + 2, 162)
in
    at + 3
end

(* A digit as its subscript glyph at text[a, a + 3); any other byte is copied. The result is
   the end of what was written. *)
fn emit_sub{c,a:nat | a + 3 <= c; c <= SZ_MAX}{v:nat | v < 256}(
    text: !BufN(c),
    at: int(a),
    b: int(v)
):<!wrt> [r:nat | a < r; r <= a + 3] int(r) =
    if (b >= 48) * (b <= 57) then let
        val () = bufn_set(text, at, 226)
        val () = bufn_set(text, at + 1, 130)
        val () = bufn_set(text, at + 2, 128 + (b - 48))
    in
        at + 3
    end else let
        val () = bufn_set(text, at, b)
    in
        at + 1
    end

(* A digit as its superscript glyph at text[a, a + 3) (one, two and three are two bytes); any other byte is
   copied. The result is the end of what was written. *)
fn emit_sup{c,a:nat | a + 3 <= c; c <= SZ_MAX}{v:nat | v < 256}(
    text: !BufN(c),
    at: int(a),
    b: int(v)
):<!wrt> [r:nat | a < r; r <= a + 3] int(r) =
    if (b >= 48) * (b <= 57) then (
        if b >= 52 orelse b = 48 then let
            val () = bufn_set(text, at, 226)
            val () = bufn_set(text, at + 1, 129)
            val () = bufn_set(text, at + 2, 176 + (b - 48))
        in
            at + 3
        end else let
            val () = bufn_set(text, at, 194)
            val () = bufn_set(
                text,
                at + 1,
                (
                    if b = 49 then
                        185
                    else if b = 50 then
                        178
                    else if b = 51 then
                        179
                    else
                        176
                )
            )
        in
            at + 2
        end
    ) else let
        val () = bufn_set(text, at, b)
    in
        at + 1
    end

(* U+2502 (a table's vertical rule) as UTF-8 at text[a, a + 3). *)
fn emit_rule{c,a:nat | a + 3 <= c; c <= SZ_MAX}(text: !BufN(c), at: int(a)):<!wrt> int(a + 3) = let
    val () = bufn_set(text, at, 226)
    val () = bufn_set(text, at + 1, 148)
    val () = bufn_set(text, at + 2, 130)
in
    at + 3
end

(* k spaces at text[a, a + k). *)
fun emit_spaces{c,a,k:nat | a + k <= c; c <= SZ_MAX} .<k>. (
    text: !BufN(c),
    at: int(a),
    left: int(k)
):<!wrt> int(a + k) =
    if left = 0 then
        at
    else let
        val () = bufn_set(text, at, CHAR_SPACE)
    in
        emit_spaces(text, at + 1, left - 1)
    end

(* k copies of U+2500 at text[a, a + 3k). *)
fun emit_dashes{c,a,k:nat | a + 3 * k <= c; c <= SZ_MAX} .<k>. (
    text: !BufN(c),
    at: int(a),
    left: int(k)
):<!wrt> int(a + 3 * k) =
    if left = 0 then
        at
    else let
        val () = bufn_set(text, at, 226)
        val () = bufn_set(text, at + 1, 148)
        val () = bufn_set(text, at + 2, 128)
    in
        emit_dashes(text, at + 3, left - 1)
    end

(* The pad entry (a byte) of the byte about to be emitted: spaces, or dashes with PAD_DASH. The
   write position is at most the text's capacity, a size, and so is the end of what was written
   (each write reserves its room first). *)
fn emit_pad{c,a,e:nat | a <= SZ_MAX; e < 256}(
    text: &BufN(c) >> BufN(c2),
    at: int(a),
    entry: int(e)
):<1> #[c2:nat] [r:nat | r <= SZ_MAX] int(r) =
    if entry = 0 then
        at
    else if entry >= PAD_DASH then let
        val () = bufn_reserve(text, at + 3 * (entry - PAD_DASH))
    in
        emit_dashes(text, at, entry - PAD_DASH)
    end else let
        val () = bufn_reserve(text, at + entry)
    in
        emit_spaces(text, at, entry)
    end

(* One source byte as the mask says: hidden (0, but a line feed stays), kept,
   a bullet, a capital, the nesting indent, a table rule or a full stop. *)
fn emit_byte{c,a:nat | a <= SZ_MAX}{v:nat | v < 256}(
    text: &BufN(c) >> BufN(c2),
    at: int(a),
    m: DocByte,
    byte: int(v)
):<1> #[c2:nat] [r:nat | r <= SZ_MAX] int(r) = let
    val () = bufn_reserve(text, at + 3)
in
    if m = MASK_BULLET then
        emit_bullet(text, at)
    else if m = MASK_SUP then
        emit_sup(text, at, byte)
    else if m = MASK_SUB then
        emit_sub(text, at, byte)
    else if m = MASK_RULE then
        emit_rule(text, at)
    else if m = MASK_INDENT then
        emit_spaces(text, at, 2)
    else if m = MASK_DOT then let
        val () = bufn_set(text, at, CHAR_DOT)
    in
        at + 1
    end else if m = MASK_CAPITAL then let
        val () = bufn_set(
            text,
            at,
            (
                if (byte >= CHAR_LOWER_A) * (byte <= CHAR_LOWER_Z) then
                    byte - 32
                else
                    byte
            ): ByteValue
        )
    in
        at + 1
    end else if m <> 0 orelse byte = 10 then let
        val () = bufn_set(text, at, byte)
    in
        at + 1
    end else
        at
end

(* Position i of n: mask, pad and map word i are inside by i + left <= n; the
   text grows as bytes and pads are written (each write reserves its room). *)
fun project
    {nD1,tD1:nat}
    {cm,cq,ct,cp,k,i:nat |
        i + k <= cm;
        i + k <= cq;
        4 * (i + k) + 4 <= cp;
        i + k <= tD1;
        cp <= SZ_MAX
    }
    .<k>.
(
    left: int(k),
    d: !DocOf(nD1, tD1),
    mask: !BufN(cm),
    pad: !BufN(cq),
    text: &BufN(ct) >> BufN(ct2),
    map: !BufN(cp),
    i: int(i),
    at: [a:nat | a <= SZ_MAX] int(a)
):<1> #[ct2:nat] [r:nat | r <= SZ_MAX] int(r) =
    if left = 0 then let
        val () = bufn_set32(map, i, at)
    in
        at
    end else let
        val () = bufn_set32(map, i, at)
        val m = bufn_get(mask, i)
        val entry = bufn_get(pad, i)
        val byte = doc_byte_at(d, i)
        val at1 = emit_pad(text, at, entry)
        val at2 = emit_byte(text, at1, m, byte)
    in
        project(left - 1, d, mask, pad, text, map, i + 1, at2)
    end

(* A document past this size gets an empty projection: the byte counts below stay inside int. *)
macdef VISUAL_PROJECTION_MAX_BYTES = 268435454

stadef PROJECTION_MAX = 268435454

(* Mask, pad, text and map are sized for n bytes where they are made; bufn_reserve
   restates the capacities as static indices (no-ops then, but for the text). *)
fn project_run{nD1,tD1:nat}{cm,cq,ct,cp,m:nat | m <= tD1; m <= PROJECTION_MAX}(
    d: !DocOf(nD1, tD1),
    mask: &BufN(cm) >> BufN(cm2),
    pad: &BufN(cq) >> BufN(cq2),
    text: &BufN(ct) >> BufN(ct2),
    map: &BufN(cp) >> BufN(cp2),
    m: int(m)
):<1> #[cm2,cq2,ct2,cp2:nat] void = let
    val () = bufn_reserve(mask, m)
    val () = bufn_reserve(pad, m)
    val () = bufn_reserve(text, 3 * m)
    val () = bufn_reserve(map, 4 * m + 4)
    val length = project(m, d, mask, pad, text, map, 0, 0)
    val l = length
    val () = bufn_reserve(text, l)
    val () = bufn_set_len(text, l)
in
    ()
end

(* The n bytes of the text: n past the end of the text is the end of the text. *)
fn project_all{nD1,tD1:nat}{cm,cq,ct,cp:nat}(
    d: !DocOf(nD1, tD1),
    mask: &BufN(cm) >> BufN(cm2),
    pad: &BufN(cq) >> BufN(cq2),
    text: &BufN(ct) >> BufN(ct2),
    map: &BufN(cp) >> BufN(cp2),
    n: [nn:nat | nn <= PROJECTION_MAX] int(nn)
):<1> #[cm2,cq2,ct2,cp2:nat] void = let
    val t = doc_text_len(d)
in
    if n > t then
        project_run(d, mask, pad, text, map, t)
    else
        project_run(d, mask, pad, text, map, n)
end

fn project_buffers{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    mask: &Buf >> _,
    pad: &Buf >> _,
    text: &Buf >> _,
    map: &Buf >> _,
    n: [nn:nat | nn <= PROJECTION_MAX] int(nn)
):<1> void = let
    val () = buf_index_var(mask)
    val () = buf_index_var(pad)
    val () = buf_index_var(text)
    val () = buf_index_var(map)
    val () = project_all(d, mask, pad, text, map, n)
    val () = buf_unindex_var(map)
    val () = buf_unindex_var(text)
    val () = buf_unindex_var(pad)
    val () = buf_unindex_var(mask)
in
    ()
end

fn projected_bytes{t:nat}(t: int(t)):<> [k:nat | k <= PROJECTION_MAX] int(k) =
    if t > VISUAL_PROJECTION_MAX_BYTES then 0 else t

implement visual_projection_make(d, key, notes) = let
    val n = projected_bytes(doc_text_len(d))
    var vkey: VisualKey = key
    var mask = buf_make(max(1, n))
    val () = buf_zero(mask)
    var pad = buf_make(max(1, n))
    val () = buf_zero(pad)
    val () = mask_fill_at(mask, 0, n, 1)
    val () = nodes(d, doc_node_count(d), vkey, mask, 0, 0)
    var held: WorkReports = WorkReportsNil()
    val () = table_pads(held, d, doc_node_count(d), vkey, mask, pad, 0)
    val () = notes := work_reports_in_order(held)
    var text = buf_make(max(1, n * 3))
    var map = buf_make((n + 1) * 4)
    val () = project_buffers(d, mask, pad, text, map, n)
    val () = buf_free(mask)
    val () = buf_free(pad)
    (* nlines+1 row offsets, nlines wrap targets, then the pending-line count (visual_rows.sats).
       At DOC_LINE_MAX lines the byte count, 4 * (2 * DOC_LINE_MAX + 2) = 2^31, does not fit an
       int; a count past SZ_MAX bytes ends the process in buf_make, so past it SZ_MAX + 1 is asked
       for instead (the product itself was checked before and ended it too). *)
    val words = doc_nlines(d) * 2 + 2
    val bytes = (
        if words <= SZ_MAX_VALUE / 4 then
            words * WORD32_BYTES
        else
            SZ_MAX_VALUE + 1
    ): [k:nat] int(k)
    var lines = buf_make(bytes)
    val () = buf_zero(lines)
    val () = buf_extend(lines, bytes)
in
    VisualRows(
        text,
        map,
        lines,
        buf_index_open(buf_make(VISUAL_PROJECTION_MAKE_BUFFER_INITIAL_BYTES)),
        0,
        key,
        visual_plans_make(VISUAL_ROW_PLAN_CACHE_ENTRIES, doc_nlines(d))
    )
end
