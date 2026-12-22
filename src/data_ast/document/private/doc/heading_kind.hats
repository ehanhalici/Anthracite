#define HEADING_SECTION_GAP_PIXELS 24

implement heading_kind(level) =
    case+ level of
    | 1 => KH1
    | 2 => KH2
    | 3 => KH3
    | 4 => KH4
    | 5 => KH5
    | _ => KH6

implement task_mark_of(c) =
    if ieq(c, 32) then
        TaskTodo
    else if ieq(c, 120) orelse ieq(c, 88) then
        TaskDone
    else if ieq(c, 47) then
        TaskProgress
    else
        TaskOther

implement task_next_mark(m) =
    case+ m of
    | TaskTodo() => TaskDone
    | TaskDone() => TaskProgress
    | TaskProgress() => TaskTodo
    | TaskOther() => TaskTodo

implement task_mark_byte(m) =
    case+ m of
    | TaskTodo() => 32
    | TaskDone() => 120
    | TaskProgress() => 47
    | TaskOther() => 32

implement is_kind(k, expect) = ieq(kind_code(k), kind_code(expect))

fun style_bit(k: NodeKind):<1> StyleBits =
    if is_kind(k, KBold) then
        STYLE_BOLD
    else if is_kind(k, KItalic) then
        STYLE_ITALIC
    else if is_kind(k, KStrike) then
        STYLE_STRIKE
    else if is_kind(k, KHigh) then
        STYLE_HIGH
    else if is_kind(k, KLink) orelse is_kind(k, KWiki) orelse is_kind(k, KUrl) then
        STYLE_LINK
    else if is_kind(k, KCode) orelse is_kind(k, KCodeSpan) then
        STYLE_CODE
    else if is_kind(k, KMath) orelse is_kind(k, KMathb) orelse is_kind(k, KMathBlock) then
        STYLE_MATH
    else if is_heading(k) then
        STYLE_HEADING
    else if is_kind(k, KQuote) orelse is_kind(k, KCallout) then
        STYLE_QUOTE
    else
        0

fn lor_int(a: StyleBits, b: StyleBits):<> int =
    g0uint2int_uint_int(g0uint_lor(g0int2uint_int_uint(a), g0int2uint_int_uint(b)))

(* Is the flag among the flags? *)
fun has_flag(flags: NodeFlags, flag: NodeFlags):<1> bool = anth_iand(flags, flag) != 0

(* The or of two style sets, or the error that it fell outside a set (bits 0 then). *)
typedef StyleOr = [b:bool][v:nat | v < STYLE_BITS_LIMIT; b || v == 0] @{
    fits = bool(b),
    bits = int(v)
}

(* The or of two style sets: the g0 or of their bits, indexed once as the 32-bit int it is
   (llint_of_any_int) and checked against the set's range. The solver does not see that an or of
   two sets below STYLE_BITS_LIMIT (a power of two) stays below it, so the check returns the
   outside case as an error the caller handles. *)
fn bits_or(a: StyleBits, b: StyleBits):<> StyleOr = let
    val r = int_of_llint(llint_of_any_int(lor_int(a, b)))
in
    if r >= 0 then
        if r < 8192 then
            @{fits = true, bits = r}
        else
            @{fits = false, bits = 0}
    else
        @{fits = false, bits = 0}
end

(* The union of two style sets; an or outside a set (bits_or's error) adds nothing to a. *)
fn style_join(a: StyleBits, b: StyleBits):<> StyleBits =
    case+ bits_or(a, b) of
    | @{fits = true, bits = s} => s
    | @{fits = false, bits = _} => a

(* The style bits a node's flags carry: the HTML tags u, kbd, sub, sup and the
   footnote marker (a superscript). *)
fun flag_style_bit(fl: NodeFlags, flag: NodeFlags, bit: StyleBits):<1> StyleBits =
    if has_flag(fl, flag) then bit else 0

fun flag_style(fl: NodeFlags):<1> StyleBits =
    style_join(
        style_join(
            flag_style_bit(fl, FL_UNDERLINE, STYLE_UNDER),
            flag_style_bit(fl, FL_KBD, STYLE_CODE)
        ),
        style_join(flag_style_bit(fl, FL_SUB, STYLE_SUB), flag_style_bit(fl, FL_SUP, STYLE_SUP))
    )

(* The error bit of a node's flags. *)
fun flag_error_style(fl: NodeFlags):<1> StyleBits =
    if has_flag(fl, FL_ERROR) then STYLE_ERROR else 0

(* The style bits of node c and its ancestors, joined into acc: doc_node_add links a node only to an
   earlier parent, so the parent index falls each step and c is the measure; a link that does not
   move back ends the climb. *)
fun ast_style_up{n,t:nat}{c:nat | c < n} .<c>. (
    d: !DocOf(n, t),
    c: int(c),
    acc: StyleBits
):<1> StyleBits = let
    val k = doc_node_kind_at(d, c)
    val fl = doc_node_flags_at(d, c)
    val bit = style_join(style_bit(k), flag_style(fl))
    val header_bit: StyleBits = (
        if is_kind(k, KTableRow) andalso has_flag(fl, FL_HEADER_ROW) then
            STYLE_BOLD
        else
            0
    )
    val p = doc_node_parent_at(d, c)
    val n_acc = style_join(acc, style_join(bit, style_join(flag_error_style(fl), header_bit)))
in
    if p < 0 then
        n_acc
    else if p < c then
        ast_style_up(d, p, n_acc)
    else
        n_acc
end

(* A node outside the table has no style bits. *)
implement ast_style(d, i) = let
    val nn = doc_node_count(d)
in
    case+ node_ix(nn, i) of
    | @{found = false, at = _} => 0
    | @{found = true, at = k} => let
            val self_fl = doc_node_flags_at(d, k)
            val init = style_join(
                flag_error_style(self_fl),
                style_join(flag_style(self_fl), style_bit(doc_node_kind_at(d, k)))
            )
            val p = doc_node_parent_at(d, k)
        in
            if p < 0 then
                init
            else if p < k then
                ast_style_up(d, p, init)
            else
                init
        end
end

implement doc_heading_scale_of(k) =
    if is_kind(k, KH1) then
        @(7, 4)
    else if is_kind(k, KH2) then
        @(3, 2)
    else if is_kind(k, KH3) then
        @(5, 4)
    else if is_kind(k, KH4) then
        @(23, 20)
    else if is_kind(k, KH5) then
        @(11, 10)
    else
        @(1, 1)

implement doc_heading_top_pad_of(k) =
    if is_kind(k, KH1) then
        14
    else if is_kind(k, KH2) then
        10
    else if is_kind(k, KH3) then
        8
    else if is_kind(k, KH4) then
        6
    else if is_kind(k, KH5) then
        4
    else
        0

implement doc_heading_bottom_pad_of(k) =
    if is_kind(k, KH1) then
        10
    else if is_kind(k, KH2) then
        8
    else if is_kind(k, KH3) then
        6
    else if is_kind(k, KH4) then
        6
    else if is_kind(k, KH5) then
        4
    else
        0

implement doc_heading_line_top_pad(line, k) = let
    val pad = doc_heading_top_pad_of(k)
in
    if line > 0 andalso pad > 0 then
        pad + HEADING_SECTION_GAP_PIXELS
    else
        pad
end

implement doc_raw_lines(d, read) =
    if is_on(read) orelse not(doc_cursor_active(d)) then
        @(~1, ~2)
    else let
        prval () = doc_bounds(d)
        val c = doc_caret(d)
        val a = doc_anchor(d)
        val l0 = doc_line_of(d, min(c, a))
        val l1 = doc_line_of(d, max(c, a))
    in
        @(l0, l1)
    end

implement doc_line_is_preview(d, read, line) = let
    val @(l0, l1) = doc_raw_lines(d, read)
in
    line < l0 orelse line > l1
end

fun find_line_heading_scan{n,t:nat | n <= DOC_NODE_MAX}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    i: int(i),
    nn: int(n),
    st: Sz,
    en: Sz
):<1> NodeKind =
    if i >= nn then
        KNone
    else let
        val ns = doc_node_start_at(d, i)
    in
        if ns >= en then
            KNone
        else let
            val k = doc_node_kind_at(d, i)
        in
            if ns >= st andalso is_heading(k) then
                k
            else
                find_line_heading_scan(d, i + 1, nn, st, en)
        end
    end

fun find_line_first_node{n,t:nat | n <= DOC_NODE_MAX}{lo,hi:nat | lo <= hi; hi <= n} .<hi-lo>. (
    d: !DocOf(n, t),
    lo: int(lo),
    hi: int(hi),
    st: Sz
):<1> [r:int | lo <= r; r <= hi] int(r) =
    if lo >= hi then
        lo
    else let
        val mid = lo + (hi - lo) / 2
    in
        if doc_node_start_at(d, mid) < st then
            find_line_first_node(d, mid + 1, hi, st)
        else
            find_line_first_node(d, lo, mid, st)
    end

implement doc_line_heading_kind(d, line) = let
    val n = doc_node_count(d)
    val nlines = doc_nlines(d)
in
    if n <= 0 then
        KNone
    else if line >= nlines then
        KNone
    else let
        prval () = doc_bounds(d)
        val st = doc_line_start(d, line)
        val en = (
            if line + 1 < nlines then
                doc_line_start(d, line + 1)
            else
                doc_text_len(d)
        ): DocPos
        val i0 = find_line_first_node(d, 0, n, st)
    in
        find_line_heading_scan(d, i0, n, st, en)
    end
end

primplement doc_bounds(d) =
    case+ d of
    | DOC(s) => let
            prval () = gap_bounds(s.gap)
        in
            nodes_bounds(s.nodes)
        end

implement doc_node_count(d) =
    case+ d of
    | @DOC(s) => let
            prval () = nodes_bounds(s.nodes)
            val n = nodes_count(s.nodes)
        in
            fold@(d);
            n
        end

implement doc_text_len(d) =
    case+ d of
    | @DOC(s) => let
            prval () = gap_bounds(s.gap)
            val t = gap_len(s.gap)
        in
            fold@(d);
            t
        end

implement node_ix(n, i) = let
    val [k:int] k = airlock_int(i)
in
    if k < 0 then
        @{found = false, at = 0}
    else if k < n then
        @{found = true, at = k}
    else
        @{found = false, at = 0}
end

implement text_ix(t, p) = let
    val [k:int] k = airlock_int(p)
in
    if k < 0 then
        @{found = false, at = 0}
    else if k < t then
        @{found = true, at = k}
    else
        @{found = false, at = 0}
end

implement doc_node_kind_at(d, i) = kind_of((node_get(d, i)).kind)

implement doc_node_start_at(d, i) = (node_get(d, i)).start

implement doc_node_end_at(d, i) = (node_get(d, i)).finish

implement doc_node_depth_at(d, i) = (node_get(d, i)).depth

implement doc_node_collapsed_at(d, i) = toggle_of((node_get(d, i)).collapsed = 1)

implement doc_node_parent_at(d, i) = (node_get(d, i)).parent

implement doc_node_next_sib_at(d, i) = (node_get(d, i)).next_sib

implement doc_node_first_child_at(d, i) = (node_get(d, i)).first_child

implement doc_node_hidden_at(d, i) = toggle_of((node_get(d, i)).hidden = 1)

implement doc_node_aux_at(d, i) = (node_get(d, i)).aux

implement doc_node_cstart_at(d, i) = (node_get(d, i)).cstart

implement doc_node_cend_at(d, i) = (node_get(d, i)).cend

implement doc_node_subend_at(d, i) = (node_get(d, i)).subend

implement doc_node_flags_at(d, i) = (node_get(d, i)).flags

implement doc_node_set_aux_at(d, i, aux) = let
    var row = node_get(d, i)
    val () = row.aux := aux
in
    node_set(d, i, row)
end

implement doc_node_set_next_sib_at(d, i, sib) = let
    var row = node_get(d, i)
    val () = row.next_sib := sib
in
    node_set(d, i, row)
end

implement doc_node_extent_at(d, i) =
    case+ d of
    | @DOC(s) => let
            prval () = nodes_bounds(s.nodes)
            val h = layout_node_extent(s.lay, i, lines_held(s.lines))
        in
            fold@(d);
            h
        end

implement doc_node_top_at(d, i) =
    case+ d of
    | @DOC(s) => let
            prval () = nodes_bounds(s.nodes)
            val y = layout_node_top(s.lay, i, lines_held(s.lines))
        in
            fold@(d);
            y
        end

fun doc_node_set_hidden_at{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    i: int(i),
    v: Toggle
):<1> void = let
    var row = node_get(d, i)
    val () = row.hidden := toggle_int(v)
in
    node_set(d, i, row)
end

implement doc_layout_store_node_extent(d, i, height) = let
    prval () = doc_bounds(d)
    val line_count = d_nlines(d)
    val () = ensure_layout_capacity(d, layout_node_need(i, line_count))
in
    case+ d of
    | @DOC(s) => let
            val () = layout_node_store_extent(s.lay, i, height, line_count)
        in
            fold@(d)
        end
end

implement doc_layout_store_node_top(d, i, y) = let
    prval () = doc_bounds(d)
    val line_count = d_nlines(d)
    val () = ensure_layout_capacity(d, layout_node_need(i, line_count))
in
    case+ d of
    | @DOC(s) => let
            val () = layout_node_store_top(s.lay, i, y, line_count)
        in
            fold@(d)
        end
end
