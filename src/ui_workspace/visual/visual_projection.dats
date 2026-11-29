#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef VISUAL_PROJECTION_MAKE_BUFFER_INITIAL_BYTES = 256

staload "airlock.sats"
staload "mem.sats"
staload "flag.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/visual/visual_layout.sats"

(* A position outside the natural numbers is rejected visibly: the caller skips its work. *)
fun reject_position(what: string, x: int): void =
    println!(
        "event=visual_projection status=rejected reason=negative_position what=",
        what,
        " value=",
        x
    )

(* mask[i, i + left) = v; the entry proves i + left <= capacity (bufn_reserve
   states it as a static index, a no-op while the mask covers the document). *)
fun span_fill{c,n,i:nat | i + n <= c} .<n>. (
    left: int(n),
    mask: !BufN(c),
    i: int(i),
    v: int
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(mask, i, v)
    in
        span_fill(left - 1, mask, i + 1, v)
    end

fun span_fill_in{c,a,b:nat}(
    mask: &BufN(c) >> BufN(c2),
    a: int(a),
    b: int(b),
    v: int
): #[c2:nat] void = let
    val () = bufn_reserve(mask, b)
in
    if a > b then () else span_fill(b - a, mask, a, v)
end

fun mask_fill_at{a,b:nat}(mask: &Buf >> _, a: int(a), b: int(b), v: int): void = let
    val () = buf_index_var(mask)
    val () = span_fill_in(mask, a, b, v)
in
    buf_unindex_var(mask)
end

fun mask_fill(mask: &Buf >> _, lo: int, hi: int, v: int): void = let
    val a = airlock_int(lo)
    val b = airlock_int(hi)
in
    if a >= 0 then (
        if b >= 0 then
            mask_fill_at(mask, a, b, v)
        else
            reject_position("mask_end", b)
    ) else
        reject_position("mask_start", a)
end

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
(* A pad entry holds the count of spaces (or of "─" when PAD_DASH is added)
   emitted before its byte; a count past PAD_MAX is cut to it. *)
macdef PAD_MAX = 120
macdef PAD_DASH = 128
macdef TABLE_COLUMNS = 64

fun mask_at_k{k:nat}(mask: &Buf >> _, k: int(k)): int = let
    val () = buf_index_var(mask)
    val () = bufn_reserve(mask, k + 1)
    val v = bufn_get(mask, k)
    val () = buf_unindex_var(mask)
in
    v
end

(* A negative position is rejected visibly and reads as hidden (0). *)
fun mask_at(mask: &Buf >> _, i: int): int = let
    val k = airlock_int(i)
in
    if k >= 0 then
        mask_at_k(mask, k)
    else let
        val () = reject_position("mask_at", k)
    in
        0
    end
end

fun pad_set_k{k:nat}(pad: &Buf >> _, k: int(k), v: int): void = let
    val () = buf_index_var(pad)
    val () = bufn_reserve(pad, k + 1)
    val () = bufn_set(pad, k, v)
    val () = buf_unindex_var(pad)
in
end

fun pad_set(pad: &Buf >> _, i: int, v: int): void = let
    val k = airlock_int(i)
in
    if k >= 0 then
        pad_set_k(pad, k, v)
    else
        reject_position("pad_set", k)
end

fun widths_get(widths: !BufN(256), col: int): int =
    case+ node_ix(TABLE_COLUMNS, col) of
    | @{found = true, at = k} => bufn_get32(widths, k)
    | @{found = false, at = _} => 0

fun widths_set(widths: !BufN(256), col: int, v: int): void =
    case+ node_ix(TABLE_COLUMNS, col) of
    | @{found = true, at = k} => bufn_set32(widths, k, v)
    | @{found = false, at = _} => ()

fun widths_zero{k:nat | k <= 64} .<64-k>. (widths: !BufN(256), k: int(k)): void =
    if k < 64 then let
        val () = bufn_set32(widths, k, 0)
    in
        widths_zero(widths, k + 1)
    end else
        ()

fun is_blank_byte(b: int): bool = ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB)

(* A byte the cell draws: kept by the mask and not a blank. *)
fun cell_shows{n,t:nat}(d: !DocOf(n, t), mask: &Buf >> _, p: int, e: int): bool =
    if ieq(mask_at(mask, p), 0) then
        false
    else (
        case+ doc_byte_in(d, p, e) of
        | @{found = true, at = b} => not(is_blank_byte(b))
        | @{found = false, at = _} => false
    )

fun cell_first{n,t:nat}{p,e:nat | p <= e} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if cell_shows(d, mask, p, e) then
            p
        else
            cell_first(d, mask, p + 1, e)
    ) else
        p

fun cell_last{n,t:nat}{a,e:nat | a <= e} .<e-a>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    a: int(a),
    e: int(e),
    limit: int
): [q:nat | a <= q; q <= e] int(q) =
    if e > a then (
        if cell_shows(d, mask, e - 1, limit) then
            e
        else
            cell_last(d, mask, a, e - 1, limit)
    ) else
        e

(* The codepoints the mask keeps in [p, e): UTF-8 continuation bytes are not counted. *)
fun shown_cps{n,t:nat}{p,e:nat | p <= e} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p: int(p),
    e: int(e),
    acc: int
): int =
    if p < e then let
        val kept = ine(mask_at(mask, p), 0)
        val one = (
            case+ doc_byte_in(d, p, e) of
            | @{found = true, at = b} => (
                    if kept andalso (b < 128 orelse b >= 192) then
                        1
                    else
                        0
                )
            | @{found = false, at = _} => 0
        ): int
    in
        shown_cps(d, mask, p + 1, e, acc + one)
    end else
        acc

(* The trimmed content [a, b) of the cell [cs, ce): blanks and hidden markup at
   either end are outside it. *)
fun cell_content{n,t:nat}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    cs: int,
    ce: int,
    a: &int >> _,
    b: &int >> _
): void = let
    val s = airlock_int(cs)
    val e = airlock_int(ce)
in
    if s >= 0 then (
        if s > e then
            (a := ce; b := ce)
        else let
            val first = cell_first(d, mask, s, e)
            val last = cell_last(d, mask, first, e, ce)
        in
            (a := first; b := last)
        end
    ) else let
        val () = reject_position("cell_start", s)
    in
        (a := ce; b := ce)
    end
end

fun is_pipe_at{n,t:nat}(d: !DocOf(n, t), p: int, e: int): bool = (
    case+ doc_byte_in(d, p, e) of
      @{found = true, at = b} => ieq(b, CHAR_PIPE)
    | @{found = false, at = _} => false
)

(* The end of the segment from p: the next pipe, or e. *)
fun seg_end{n,t:nat}{p,e:nat | p <= e} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if is_pipe_at(d, p, e) then
            p
        else
            seg_end(d, p + 1, e)
    ) else
        p

fun blank_at{n,t:nat}(d: !DocOf(n, t), p: int, e: int): bool = (
    case+ doc_byte_in(d, p, e) of
      @{found = true, at = b} => is_blank_byte(b)
    | @{found = false, at = _} => false
)

fun plain_first{n,t:nat}{p,e:nat | p <= e} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e)
): [q:nat | p <= q; q <= e] int(q) =
    if p < e then (
        if blank_at(d, p, e) then
            plain_first(d, p + 1, e)
        else
            p
    ) else
        p

fun plain_last{n,t:nat}{a,e:nat | a <= e} .<e-a>. (
    d: !DocOf(n, t),
    a: int(a),
    e: int(e)
): [q:nat | a <= q; q <= e] int(q) =
    if e > a then (
        if blank_at(d, e - 1, e) then
            plain_last(d, a, e - 1)
        else
            e
    ) else
        e

(* The alignment of column col from the delimiter row segments of [p, e): 0 left,
   1 centre, 2 right ("--:" right, ":-:" centre). *)
fun delim_align_at{n,t:nat}{p,e:nat | p <= e} .<e-p>. (
    d: !DocOf(n, t),
    p: int(p),
    e: int(e),
    seg: int,
    col: int
): int = let
    val q = seg_end(d, p, e)
in
    if ieq(seg, col) then let
        val a = plain_first(d, p, q)
        val z = plain_last(d, a, q)
    in
        if a < z then let
            val lc = (
                case+ doc_byte_in(d, a, e) of
                  @{found = true, at = b} => ieq(b, CHAR_COLON)
                | @{found = false, at = _} => false
            )
            val rc = (
                case+ doc_byte_in(d, z - 1, e) of
                  @{found = true, at = b} => ieq(b, CHAR_COLON)
                | @{found = false, at = _} => false
            )
        in
            if lc andalso rc then 1 else if rc then 2 else 0
        end else
            0
    end else if q < e then
        delim_align_at(d, q + 1, e, seg + 1, col)
    else
        0
end

(* The positions of a range from outside are parsed once, then used as proven. *)
fun plain_first_dyn{n,t:nat}(d: !DocOf(n, t), s: int, e: int): int = let
    val [p:int] p = airlock_int(s)
    val [q:int] q = airlock_int(e)
in
    if p >= 0 then
        (if p <= q then plain_first(d, p, q) else s)
    else let
        val () = reject_position("plain_first", p)
    in
        s
    end
end

fun shown_cps_dyn{n,t:nat}(d: !DocOf(n, t), mask: &Buf >> _, a: int, b: int): int = let
    val [p:int] p = airlock_int(a)
    val [q:int] q = airlock_int(b)
in
    if p >= 0 then
        (if p <= q then shown_cps(d, mask, p, q, 0) else 0)
    else let
        val () = reject_position("shown_cps", p)
    in
        0
    end
end

(* The delimiter row [s, e) starts after its leading pipe, if it has one. *)
fun delim_body_start{n,t:nat}(d: !DocOf(n, t), s: int, e: int): int = let
    val a = plain_first_dyn(d, s, e)
in
    if is_pipe_at(d, a, e) then iadd(a, 1) else a
end

fun delim_align{n,t:nat}(d: !DocOf(n, t), s: int, e: int, col: int): int = let
    val b = delim_body_start(d, s, e)
    val [p:int] p = airlock_int(b)
    val [q:int] q = airlock_int(e)
in
    if p >= 0 then (
        if p <= q then
            delim_align_at(d, p, q, 0, col)
        else
            0
    ) else let
        val () = reject_position("delim_align", p)
    in
        0
    end
end

fun cell_in_raw{n,t:nat}(d: !DocOf(n, t), key: &VisualKey, st: int): bool = let
    val line = doc_line_of(d, st)
in
    ige(line, key.rawStart) andalso ile(line, key.rawFinish)
end

(* One cell: its width counts toward the column. Rows on a raw line are left out. *)
fun cell_width_row{n,t:nat}{k:nat} .<k>. (
    fuel: int(k),
    d: !DocOf(n, t),
    n: int(n),
    mask: &Buf >> _,
    widths: !BufN(256),
    c: int
): void =
    if fuel = 0 then
        ()
    else (
        case+ node_ix(n, c) of
        | @{found = false, at = _} => ()
        | @{found = true, at = ci} => let
                val () = (
                    if is_kind(doc_node_kind_at(d, ci), KTableCell) then let
                        var a: int = 0
                        var b: int = 0
                        val () = cell_content(
                            d,
                            mask,
                            doc_node_start_at(d, ci),
                            doc_node_end_at(d, ci),
                            a,
                            b
                        )
                        val w = shown_cps_dyn(d, mask, a, b)
                        val col = doc_node_aux_at(d, ci)
                    in
                        if igt(w, widths_get(widths, col)) then
                            widths_set(widths, col, w)
                        else
                            ()
                    end else
                        ()
                )
            in
                cell_width_row(fuel - 1, d, n, mask, widths, doc_node_next_sib_at(d, ci))
            end
    )

fun table_widths{n,t:nat}{k:nat} .<k>. (
    fuel: int(k),
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    widths: !BufN(256),
    row: int
): void =
    if fuel = 0 then
        ()
    else (
        case+ node_ix(n, row) of
        | @{found = false, at = _} => ()
        | @{found = true, at = ri} => let
                val () = (
                    if is_kind(doc_node_kind_at(d, ri), KTableRow)
                        andalso not(cell_in_raw(d, key, doc_node_start_at(d, ri)))
                    then
                        cell_width_row(n, d, n, mask, widths, doc_node_first_child_at(d, ri))
                    else
                        ()
                )
            in
                table_widths(fuel - 1, d, n, key, mask, widths, doc_node_next_sib_at(d, ri))
            end
    )

(* The space before the content and the space after it: one blank gap each side
   plus the alignment share of the column's slack. *)
fun cell_gaps(gap: int, align: int, left: &int >> _, right: &int >> _): void =
    if ieq(align, 2) then
        (left := 1 + gap; right := 1)
    else if ieq(align, 1) then (
        left := 1 + idiv(gap, 2);
        right := 1 + gap - idiv(gap, 2)
    ) else
        (left := 1; right := 1 + gap)

fun cap_pad(n: int): int = imin(n, PAD_MAX)

fun pad_cells{n,t:nat}{k:nat} .<k>. (
    fuel: int(k),
    d: !DocOf(n, t),
    n: int(n),
    mask: &Buf >> _,
    pad: &Buf >> _,
    widths: !BufN(256),
    dst: int,
    den: int,
    c: int
): void =
    if fuel = 0 then
        ()
    else (
        case+ node_ix(n, c) of
        | @{found = false, at = _} => ()
        | @{found = true, at = ci} => let
                val () = (
                    if is_kind(doc_node_kind_at(d, ci), KTableCell) then let
                        val cs = doc_node_start_at(d, ci)
                        val ce = doc_node_end_at(d, ci)
                        val col = doc_node_aux_at(d, ci)
                        val cw = widths_get(widths, col)
                    in
                        if igt(cw, 0) then let
                            var a: int = 0
                            var b: int = 0
                            val () = cell_content(d, mask, cs, ce, a, b)
                            val w = shown_cps_dyn(d, mask, a, b)
                            val align = delim_align(d, dst, den, col)
                            var left: int = 1
                            var right: int = 1
                            val () = cell_gaps(isub(cw, w), align, left, right)
                            val () =
                                if ilt(cs, a) then
                                    mask_fill(mask, cs, a, 0)
                                else
                                    ()
                            val () =
                                if ilt(b, ce) then
                                    mask_fill(mask, b, ce, 0)
                                else
                                    ()
                        in
                            if ilt(a, b) then (
                                pad_set(pad, a, cap_pad(left));
                                pad_set(pad, ce, cap_pad(right))
                            ) else
                                pad_set(pad, ce, cap_pad(iadd(iadd(left, right), w)))
                        end else
                            ()
                    end else
                        ()
                )
            in
                pad_cells(fuel - 1, d, n, mask, pad, widths, dst, den, doc_node_next_sib_at(d, ci))
            end
    )

(* A row: each cell's content gets its gap and alignment pad. *)
fun pad_rows{n,t:nat}{k:nat} .<k>. (
    fuel: int(k),
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    pad: &Buf >> _,
    widths: !BufN(256),
    dst: int,
    den: int,
    row: int
): void =
    if fuel = 0 then
        ()
    else (
        case+ node_ix(n, row) of
        | @{found = false, at = _} => ()
        | @{found = true, at = ri} => let
                val () = (
                    if is_kind(doc_node_kind_at(d, ri), KTableRow)
                        andalso not(cell_in_raw(d, key, doc_node_start_at(d, ri)))
                    then
                        pad_cells(
                            n,
                            d,
                            n,
                            mask,
                            pad,
                            widths,
                            dst,
                            den,
                            doc_node_first_child_at(d, ri)
                        )
                    else
                        ()
                )
            in
                pad_rows(
                    fuel - 1,
                    d,
                    n,
                    key,
                    mask,
                    pad,
                    widths,
                    dst,
                    den,
                    doc_node_next_sib_at(d, ri)
                )
            end
    )

(* The delimiter row draws as a rule: its pipes are vertical rules and each
   segment end carries dashes as wide as its column. *)
fun delim_segments{n,t:nat}{p,e:nat | p <= e} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    pad: &Buf >> _,
    widths: !BufN(256),
    p: int(p),
    e: int(e),
    seg: int
): void = let
    val q = seg_end(d, p, e)
    val cw = widths_get(widths, seg)
    val () =
        if igt(cw, 0) then
            pad_set(pad, q, iadd(PAD_DASH, cap_pad(iadd(cw, 2))))
        else
            ()
in
    if q < e then let
        val () = mask_fill(mask, q, q + 1, MASK_RULE)
    in
        delim_segments(d, mask, pad, widths, q + 1, e, seg + 1)
    end else
        ()
end

fun pad_delim{n,t:nat}(
    d: !DocOf(n, t),
    key: &VisualKey,
    mask: &Buf >> _,
    pad: &Buf >> _,
    widths: !BufN(256),
    s: int,
    e: int
): void =
    if cell_in_raw(d, key, s) then
        ()
    else let
        val a = plain_first_dyn(d, s, e)
        val () =
            if is_pipe_at(d, a, e) then
                mask_fill(mask, a, a + 1, MASK_RULE)
            else
                ()
        val b = delim_body_start(d, s, e)
        val [p:int] p = airlock_int(b)
        val [q:int] q = airlock_int(e)
    in
        if p >= 0 then (
            if p <= q then
                delim_segments(d, mask, pad, widths, p, q, 0)
            else
                ()
        ) else
            reject_position("pad_delim", p)
    end

(* The delimiter row among the children of a table: its start and end. *)
fun find_delim{n,t:nat}{k:nat} .<k>. (
    fuel: int(k),
    d: !DocOf(n, t),
    n: int(n),
    c: int,
    st: &int >> _,
    en: &int >> _
): void =
    if fuel = 0 then
        ()
    else (
        case+ node_ix(n, c) of
        | @{found = false, at = _} => ()
        | @{found = true, at = ci} =>
            if is_kind(doc_node_kind_at(d, ci), KTableDelim) then (
                st := doc_node_start_at(d, ci);
                en := doc_node_end_at(d, ci)
            ) else
                find_delim(fuel - 1, d, n, doc_node_next_sib_at(d, ci), st, en)
    )

fun pad_table{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    pad: &Buf >> _,
    i: int(i)
): void = let
    val widths = bufn_make(256)
    val () = widths_zero(widths, 0)
    var dst: int = ~1
    var den: int = ~1
    val first = doc_node_first_child_at(d, i)
    val () = find_delim(n, d, n, first, dst, den)
    val () = table_widths(n, d, n, key, mask, widths, first)
    val () = pad_rows(n, d, n, key, mask, pad, widths, dst, den, first)
    val () =
        if ige(dst, 0) then
            pad_delim(d, key, mask, pad, widths, dst, den)
        else
            ()
in
    bufn_free(widths)
end

fun table_pads{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    pad: &Buf >> _,
    i: int(i)
): void =
    if i >= n then
        ()
    else let
        val () =
            if is_kind(doc_node_kind_at(d, i), KTable) then
                pad_table(d, n, key, mask, pad, i)
            else
                ()
    in
        table_pads(d, n, key, mask, pad, i + 1)
    end

(* The node under a parent link read from node i: None when there is no parent
   (~1) or the link leaves the table. *)
fun parent_of{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): NodeIxRead(n) =
    node_ix(doc_node_count(d), doc_node_parent_at(d, i))

fun parent_kind_of{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): NodeKind = (
    case+ parent_of(d, i) of
    | @{found = false, at = _} => KNone
    | @{found = true, at = p} => doc_node_kind_at(d, p)
)

(* The list marker of an item: KMark directly under KLi. *)
fun list_mark_item{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): NodeIxRead(n) =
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

fun in_ordered_list{n,t:nat}{li:nat | li < n}(d: !DocOf(n, t), li: int(li)): bool =
    case+ parent_of(d, li) of
    | @{found = false, at = _} => false
    | @{found = true, at = list} => is_kind(doc_node_kind_at(d, list), KOl)

(* "- " of a bullet item without a task box: read mode draws it as "• ". *)
fun is_bullet_mark{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): bool =
    case+ list_mark_item(d, i) of
    | @{found = false, at = _} => false
    | @{found = true, at = li} =>
        not(in_ordered_list(d, li)) andalso ilt(doc_find_child(d, li, KTask), 0)

(* "12. " of an ordered item: read mode keeps the number as written. *)
fun is_ordered_mark{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): bool =
    case+ list_mark_item(d, i) of
    | @{found = false, at = _} => false
    | @{found = true, at = li} => in_ordered_list(d, li)

fun is_table_pipe_mark{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): bool = let
    val k = doc_node_kind_at(d, i)
    val p_k = (
        case+ parent_of(d, i) of
        | @{found = false, at = _} => KNone
        | @{found = true, at = p} => doc_node_kind_at(d, p)
    ): NodeKind
in
    is_kind(k, KMark) andalso is_kind(p_k, KTableRow)
end

fun hidden_markup{n,t:nat}{i:nat | i < n}(d: !DocOf(n, t), i: int(i)): bool = let
    val k = doc_node_kind_at(d, i)
    val p_k = (
        case+ parent_of(d, i) of
        | @{found = false, at = _} => KNone
        | @{found = true, at = p} => doc_node_kind_at(d, p)
    ): NodeKind
    val h_mark =
        is_kind(k, KMark)
            andalso not(is_bullet_mark(d, i))
            andalso not(is_ordered_mark(d, i))
            andalso not(is_table_pipe_mark(d, i))
in
    h_mark
        orelse is_kind(k, KLinkDest)
        orelse is_kind(k, KLinkTitle)
        orelse is_kind(k, KTableDelim)
        orelse is_kind(p_k, KMathb)
        orelse ine(anth_iand(doc_node_flags_at(d, i), FL_READ_HIDDEN), 0)
end

(* A quote or callout inside another one is indented: every marker after the
   first in [p, e) draws as two spaces. *)
fun indent_markers{n,t:nat}{p,e:nat | p <= e} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p: int(p),
    e: int(e),
    seen: int
): void =
    if p < e then (
        case+ doc_byte_in(d, p, e) of
        | @{found = true, at = b} =>
            if ieq(b, CHAR_GT) then let
                val () =
                    if igt(seen, 0) then
                        mask_fill(mask, p, p + 1, MASK_INDENT)
                    else
                        ()
            in
                indent_markers(d, mask, p + 1, e, seen + 1)
            end else
                indent_markers(d, mask, p + 1, e, seen)
        | @{found = false, at = _} => ()
    ) else
        ()

fun apply_callout_prefix_mask{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    i: int(i),
    st: int
): void =
    case+ parent_of(d, i) of
    | @{found = false, at = _} => ()
    | @{found = true, at = p} =>
        if is_kind(doc_node_kind_at(d, p), KCallout) andalso ige(st, 0) then let
            val ls = doc_line_start(d, doc_line_of(d, st))
        in
            if ige(ls, 0) andalso igt(st, ls) then let
                val () = mask_fill(mask, ls, st, 0)
                val [a:int] a = airlock_int(ls)
                val [b:int] b = airlock_int(st)
            in
                if a >= 0 then (
                    if a <= b then
                        indent_markers(d, mask, a, b, 0)
                    else
                        ()
                ) else
                    reject_position("callout_prefix", a)
            end else
                ()
        end else
            ()

(* Digits inside sub / sup text (and a footnote marker) are drawn as the subscript /
   superscript digit glyphs: MASK_SUP / MASK_SUB. *)
fun mask_fill_script{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    i: int(i),
    st: int,
    en: int
): void = let
    val sty = ast_style(d, i)
in
    if ine(anth_iand(sty, STYLE_SUP), 0) then
        mask_fill(mask, st, en, MASK_SUP)
    else if ine(anth_iand(sty, STYLE_SUB), 0) then
        mask_fill(mask, st, en, MASK_SUB)
    else
        ()
end

(* A front matter list item "- x" reads as " x": the dash is hidden.
   at_start says the scan is at the start of a line (only blanks so far). *)
fun hide_yaml_dashes{n,t:nat}{p,e:nat | p <= e} .<e-p>. (
    d: !DocOf(n, t),
    mask: &Buf >> _,
    p: int(p),
    e: int(e),
    at_start: bool
): void =
    if p < e then (
        case+ doc_byte_in(d, p, e) of
        | @{found = false, at = _} => ()
        | @{found = true, at = b} =>
            if ieq(b, CHAR_LF) then
                hide_yaml_dashes(d, mask, p + 1, e, true)
            else if at_start andalso is_blank_byte(b) then
                hide_yaml_dashes(d, mask, p + 1, e, true)
            else if at_start
                andalso ieq(b, CHAR_MINUS)
                andalso (
                    case+ doc_byte_in(d, p + 1, e) of
                      @{found = true, at = c} => is_blank_byte(c)
                    | @{found = false, at = _} => false
                )
            then let
                val () = mask_fill(mask, p, p + 1, 0)
            in
                hide_yaml_dashes(d, mask, p + 1, e, false)
            end else
                hide_yaml_dashes(d, mask, p + 1, e, false)
    ) else
        ()

fun hide_yaml_dashes_dyn{n,t:nat}(d: !DocOf(n, t), mask: &Buf >> _, s: int, e: int): void = let
    val [p:int] p = airlock_int(s)
    val [q:int] q = airlock_int(e)
in
    if p >= 0 then (
        if p <= q then
            hide_yaml_dashes(d, mask, p, q, true)
        else
            ()
    ) else
        reject_position("yaml_dashes", p)
end

fun apply_preview_node_mask{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    mask: &Buf >> _,
    i: int(i),
    st: int,
    en: int
): void = let
    val k = doc_node_kind_at(d, i)
    val () = apply_callout_prefix_mask(d, mask, i, st)
in
    if hidden_markup(d, i) andalso ige(st, 0) andalso ilt(st, en) then
        mask_fill(mask, st, en, 0)
    else if is_bullet_mark(d, i) andalso ige(st, 0) andalso ilt(st, en) then
        mask_fill(mask, st, iadd(st, 1), MASK_BULLET)
    else if is_kind(k, KTask) andalso ige(st, 0) andalso ilt(iadd(st, 3), en) then let
        (* "[x]" leaves two cells (the box is drawn over them); the space after it stays. *)
        val () = mask_fill(mask, st, iadd(st, 1), MASK_INDENT)
    in
        mask_fill(mask, iadd(st, 1), iadd(st, 3), 0)
    end else if is_kind(k, KEscape) andalso ige(st, 0) andalso ilt(st, en) then
        mask_fill(mask, st, iadd(st, 1), 0)
    else if is_kind(k, KRaw)
        andalso is_kind(parent_kind_of(d, i), KFm)
        andalso ige(st, 0)
        andalso ilt(st, en)
    then
        hide_yaml_dashes_dyn(d, mask, st, en)
    else if is_kind(k, KFn)
        andalso is_kind(parent_kind_of(d, i), KFndef)
        andalso ige(st, 0)
        andalso ilt(iadd(st, 3), en)
    then let
        (* "[^1]:" reads as "1.". *)
        val () = mask_fill(mask, st, iadd(st, 2), 0)
        val () = mask_fill(mask, isub(en, 2), isub(en, 1), 0)
    in
        mask_fill(mask, isub(en, 1), en, MASK_DOT)
    end else if is_table_pipe_mark(d, i) andalso ige(st, 0) andalso ilt(st, en) then
        mask_fill(mask, st, iadd(st, 1), MASK_RULE)
    else if is_kind(k, KInfo)
        andalso is_kind(parent_kind_of(d, i), KCalloutHead)
        andalso ige(st, 0)
        andalso ilt(st, en)
    then
        mask_fill(mask, st, iadd(st, 1), MASK_CAPITAL)
    else if (is_kind(k, KText) orelse is_kind(k, KRaw)) andalso ige(st, 0) andalso ilt(st, en) then
        mask_fill_script(d, mask, i, st, en)
    else if is_kind(k, KQuote) andalso ige(st, 0) then let
        val cs = doc_node_cstart_at(d, i)
        val () =
            if igt(cs, st) then
                mask_fill(mask, st, cs, 0)
            else
                ()
        val nested =
            is_kind(parent_kind_of(d, i), KQuote) orelse is_kind(parent_kind_of(d, i), KCallout)
    in
        if nested andalso igt(cs, st) then
            mask_fill(mask, st, iadd(st, 1), MASK_INDENT)
        else
            ()
    end else
        ()
end

fun apply_node_mask{n,t:nat}{i:nat | i < n}(
    d: !DocOf(n, t),
    key: &VisualKey,
    mask: &Buf >> _,
    i: int(i)
): void = let
    val st = doc_node_start_at(d, i)
    val en = doc_node_end_at(d, i)
    val line = doc_line_of(d, st)
    val l_hid = doc_is_line_hidden(d, line)
    val is_raw = ige(line, key.rawStart) andalso ile(line, key.rawFinish)
in
    if ieq(l_hid, 1) orelse is_on(doc_node_hidden_at(d, i)) then (
        if ige(st, 0) andalso ilt(st, en) then
            mask_fill(mask, st, en, 0)
        else
            ()
    ) else if not(is_raw) then
        apply_preview_node_mask(d, mask, i, st, en)
    else
        ()
end

fun nodes{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    key: &VisualKey,
    mask: &Buf >> _,
    i: int(i)
): void =
    if i >= n then
        ()
    else let
        val () = apply_node_mask(d, key, mask, i)
    in
        nodes(d, n, key, mask, i + 1)
    end

(* U+2022 as UTF-8 at text[a, a + 3). *)
fun emit_bullet{c,a:nat | a + 3 <= c}(text: !BufN(c), at: int(a)): int(a + 3) = let
    val () = bufn_set(text, at, 226)
    val () = bufn_set(text, at + 1, 128)
    val () = bufn_set(text, at + 2, 162)
in
    at + 3
end

(* A digit as its superscript (sub false) or subscript glyph at text[a, a + 3); any
   other byte is copied. The result is the end of what was written. *)
fun emit_script{c,a:nat | a + 3 <= c}(
    text: !BufN(c),
    at: int(a),
    b: int,
    sub: bool
): [r:nat | a < r; r <= a + 3] int(r) =
    if b >= 48 andalso b <= 57 then (
        if sub then let
            val () = bufn_set(text, at, 226)
            val () = bufn_set(text, at + 1, 130)
            val () = bufn_set(text, at + 2, 128 + (b - 48))
        in
            at + 3
        end else if b >= 52 orelse b = 48 then let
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
fun emit_rule{c,a:nat | a + 3 <= c}(text: !BufN(c), at: int(a)): int(a + 3) = let
    val () = bufn_set(text, at, 226)
    val () = bufn_set(text, at + 1, 148)
    val () = bufn_set(text, at + 2, 130)
in
    at + 3
end

(* k spaces at text[a, a + k). *)
fun emit_spaces{c,a,k:nat | a + k <= c} .<k>. (
    text: !BufN(c),
    at: int(a),
    left: int(k)
): int(a + k) =
    if left = 0 then
        at
    else let
        val () = bufn_set(text, at, CHAR_SPACE)
    in
        emit_spaces(text, at + 1, left - 1)
    end

(* k copies of U+2500 at text[a, a + 3k). *)
fun emit_dashes{c,a,k:nat | a + 3 * k <= c} .<k>. (
    text: !BufN(c),
    at: int(a),
    left: int(k)
): int(a + 3 * k) =
    if left = 0 then
        at
    else let
        val () = bufn_set(text, at, 226)
        val () = bufn_set(text, at + 1, 148)
        val () = bufn_set(text, at + 2, 128)
    in
        emit_dashes(text, at + 3, left - 1)
    end

(* The pad entry of the byte about to be emitted: spaces, or dashes with PAD_DASH. *)
fun emit_pad{c,a,e:nat}(
    text: &BufN(c) >> BufN(c2),
    at: int(a),
    entry: int(e)
): #[c2:nat] [r:nat] int(r) =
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
fun emit_byte{c,a:nat}(
    text: &BufN(c) >> BufN(c2),
    at: int(a),
    m: int,
    byte: int
): #[c2:nat] [r:nat] int(r) = let
    val () = bufn_reserve(text, at + 3)
in
    if ieq(m, MASK_BULLET) then
        emit_bullet(text, at)
    else if ieq(m, MASK_SUP) then
        emit_script(text, at, byte, false)
    else if ieq(m, MASK_SUB) then
        emit_script(text, at, byte, true)
    else if ieq(m, MASK_RULE) then
        emit_rule(text, at)
    else if ieq(m, MASK_INDENT) then
        emit_spaces(text, at, 2)
    else if ieq(m, MASK_DOT) then let
        val () = bufn_set(text, at, CHAR_DOT)
    in
        at + 1
    end else if ieq(m, MASK_CAPITAL) then let
        val () = bufn_set(
            text,
            at,
            (
                if ige(byte, CHAR_LOWER_A) andalso ile(byte, CHAR_LOWER_A + 25) then
                    isub(byte, 32)
                else
                    byte
            )
        )
    in
        at + 1
    end else if ine(m, 0) orelse ieq(byte, 10) then let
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
    {cm,cq,ct,cp,k,i:nat | i + k <= cm; i + k <= cq; 4 * (i + k) + 4 <= cp; i + k <= tD1}
    .<k>.
(
    left: int(k),
    d: !DocOf(nD1, tD1),
    mask: !BufN(cm),
    pad: !BufN(cq),
    text: &BufN(ct) >> BufN(ct2),
    map: !BufN(cp),
    i: int(i),
    at: [a:nat] int(a)
): #[ct2:nat] [r:nat] int(r) =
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

(* Mask, pad, text and map are sized for n bytes where they are made; bufn_reserve
   restates the capacities as static indices (no-ops then, but for the text). *)
fun project_run{nD1,tD1:nat}{cm,cq,ct,cp,m:nat | m <= tD1}(
    d: !DocOf(nD1, tD1),
    mask: &BufN(cm) >> BufN(cm2),
    pad: &BufN(cq) >> BufN(cq2),
    text: &BufN(ct) >> BufN(ct2),
    map: &BufN(cp) >> BufN(cp2),
    m: int(m)
): #[cm2,cq2,ct2,cp2:nat] void = let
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
fun project_all{nD1,tD1:nat}{cm,cq,ct,cp:nat}(
    d: !DocOf(nD1, tD1),
    mask: &BufN(cm) >> BufN(cm2),
    pad: &BufN(cq) >> BufN(cq2),
    text: &BufN(ct) >> BufN(ct2),
    map: &BufN(cp) >> BufN(cp2),
    n: [nn:nat] int(nn)
): #[cm2,cq2,ct2,cp2:nat] void = let
    val t = doc_text_len(d)
in
    if n > t then
        project_run(d, mask, pad, text, map, t)
    else
        project_run(d, mask, pad, text, map, n)
end

fun project_buffers{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    mask: &Buf >> _,
    pad: &Buf >> _,
    text: &Buf >> _,
    map: &Buf >> _,
    n: [nn:nat] int(nn)
): void = let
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

(* A document past this size gets an empty projection: the byte counts below stay inside int. *)
macdef VISUAL_PROJECTION_MAX_BYTES = 268435454

implement visual_projection_make(d, key) = let
    val n: [k:nat] int(k) =
        if igt(doc_text_len(d), VISUAL_PROJECTION_MAX_BYTES) then
            0
        else
            doc_text_len(d)
    var vkey: VisualKey = key
    var mask = buf_make(imax(1, n))
    val () = buf_zero(mask)
    var pad = buf_make(imax(1, n))
    val () = buf_zero(pad)
    val () = mask_fill(mask, 0, n, 1)
    val () = nodes(d, doc_node_count(d), vkey, mask, 0)
    val () = table_pads(d, doc_node_count(d), vkey, mask, pad, 0)
    var text = buf_make(imax(1, imul(n, 3)))
    var map = buf_make(imul(iadd(n, 1), 4))
    val () = project_buffers(d, mask, pad, text, map, n)
    val () = buf_free(mask)
    val () = buf_free(pad)
    (* nlines+1 row offsets, then the pending-line count (visual_rows_pending). *)
    val words = doc_nlines(d) + 2
    var lines = buf_make(imul(words, WORD32_BYTES))
    val () = buf_zero(lines)
    val () = buf_extend(lines, words * WORD32_BYTES)
in
    VisualRows(
        text,
        map,
        lines,
        buf_make(VISUAL_PROJECTION_MAKE_BUFFER_INITIAL_BYTES),
        0,
        key,
        visual_plans_make(VISUAL_ROW_PLAN_CACHE_ENTRIES, doc_nlines(d))
    )
end
