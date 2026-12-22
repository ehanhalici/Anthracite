#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"
staload "mem.sats"
staload "foundation/pixel.sats"
#ifdef ANTHRACITE_PHASE_PROBE
#then
staload "core_runtime/performance.sats"
#endif
staload "foundation/work_tally.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/resources/font_paint.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "ui_workspace/visual/visual_paint.sats"
staload "ui_workspace/visual/visual_plan.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/visual/visual_decor.sats"
staload "data_ast/syntax/ast.sats"

(* Where a rule sits in each visual row it crosses. Rows of a heading are taller than the body
   line, so the place follows the row's own baseline: an underline lies the body's distance
   below it (on a body row exactly where the body line puts it, 2 pixels above the line end),
   a strike line crosses the row's middle. Glyph paints carry no rule. *)
(* Nullary constructors only: the rule is an unboxed word (a non-linear Some box would be allocated per call and never freed). *)
datatype VisualRule =
      RuleNone
    | RuleUnder
    | RuleMiddle

(* The sum of two extents, less two. *)
typedef PxSum2 = [v:int | ~PX_SUM_MAX <= v; v <= PX_SUM_MAX + PX_SUM_MAX] int(v)

fn rule_offset(rule: VisualRule, row: VisualRow, body: VisualKey):<> PxSum2 =
    case+ rule of
    | RuleNone() => 0
    | RuleUnder() => row.ascent + body.height - 2 - body.ascent
    | RuleMiddle() => half(row.height)

(* A rule on a row at least half again the body size (a large heading) is one pixel thicker. *)
(* At PAINT_HEIGHT_MAX the rule is not made thicker: a height there is no row's. *)
fn thicker(height: PaintHeight, row: VisualRow, body: VisualKey):<> PaintHeight =
    if row.px < body.px + half(body.px) then
        height
    else if height < 1073741824 then
        height + 1
    else
        height

fn rule_height(
    rule: VisualRule,
    height: PaintHeight,
    row: VisualRow,
    body: VisualKey
):<> PaintHeight =
    case+ rule of
    | RuleNone() => height
    | RuleUnder() => thicker(height, row, body)
    | RuleMiddle() => thicker(height, row, body)

(* Where the rows are painted: the document's place, and how far below its row's top a band is. *)
typedef RowPlace = @{
    x = ColX,
    y = WindowY,
    scroll = DocYD,
    h = int,
    down = PxSumNat
}

fn rows_place(place: PaintPlace, down: PxSumNat):<> RowPlace =
    @{x = place.x, y = place.y, scroll = place.scroll, h = place.h, down = down}

(* The top of a visual row's paint in the window. *)
fn row_y{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    row: VisualRow,
    place: RowPlace
):<1> [v:int | ~WINDOW_Y_MAX <= v; v <= WINDOW_Y_MAX + PX_SUM_MAX] int(v) =
    docpx_window(place.y, visual_row_top(d, row), place.scroll) + place.down

(* The projected bytes a paint covers. *)
typedef RowRange = @{
    start = Sz,
    finish = Sz
}

fn fixed_row{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    i: int,
    range: RowRange,
    paint: TextPaint,
    rule: VisualRule,
    place: RowPlace,
    c: uint,
    scratch: &Buf >> _
):<1> [w:nat] int(w) = let
    val () = font_count(f, CountPaintRows)
    val @(ok, row) = visual_rows_at(rows, i)
in
    if not(ok) then
        0
    else let
        val a = max(range.start, row.start)
        val b = min(range.finish, row.finish)
        val selected: TextRange = @{start = a - row.start, finish = b - row.start}
        val sel_h =
            if igt(paint.height, 0) then
                paint.height
            else
                row.height
        val+ VisualRows(text, map, lines, data, count, body, plans) = rows
        val sel_h = rule_height(rule, sel_h, row, body)
        val operation: TextPaint = @{
            selection = paint.selection,
            range = selected,
            height = sel_h,
            style = paint.style
        }
        val y = row_y(d, row, place) + rule_offset(rule, row, body)
    in
        if ilt(a, b) then
            visual_plan_paint(f, r, rows, i, operation, place.x, y, c, scratch)
        else
            0
    end
end

fn row_paint{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    i: int,
    range: RowRange,
    paint: TextPaint,
    rule: VisualRule,
    place: RowPlace,
    c: uint,
    scratch: &Buf >> _
):<1> [w:nat] int(w) = let
    val @(ok, row) = visual_rows_at(rows, i)
in
    if not(ok) then
        0
    else let
        val old = font_get_px(f)
        val () = font_set_px_val(f, row.px)
        val result = fixed_row(f, r, d, rows, i, range, paint, rule, place, c, scratch)
        val () = font_set_px_of(f, old)
    in
        result
    end
end

fn wider{a,b:nat}(a: int(a), b: int(b)):<1> [r:nat] int(r) = if ige(a, b) then a else b

(* widest: the widest row painted so far (rows paint left to right from 0). left = rows still to visit. *)
fun walk{nD1,tD1:nat}{n,k:nat | k + n <= VISUAL_ROW_MAX_S} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    i: int(k),
    range: RowRange,
    paint: TextPaint,
    rule: VisualRule,
    place: RowPlace,
    c: uint,
    scratch: &Buf >> _,
    widest: [w:nat] int(w)
):<1> [r:nat] int(r) =
    if left = 0 then
        widest
    else let
        val @(ok, row) = visual_rows_at(rows, i)
    in
        if not(ok) then
            widest
        else let
            (* how far the row is below the view's top *)
            val below = docpx_offset(visual_row_top(d, row), place.scroll)
        in
            if ige(row.start, range.finish) orelse igt(below, place.h) then
                widest
            else let
                (* a hidden line (no height) or a row outside the view paints nothing *)
                val width = (
                    if doc_line_extent(d, doc_line_ix(d, row.line)) <= 0LL
                        orelse below + row.height < 0
                        orelse igt(below, place.h)
                    then
                        0
                    else
                        row_paint(f, r, d, rows, i, range, paint, rule, place, c, scratch)
                ): [w:nat] int(w)
            in
                walk(
                    left - 1,
                    f,
                    r,
                    d,
                    rows,
                    i + 1,
                    range,
                    paint,
                    rule,
                    place,
                    c,
                    scratch,
                    wider(widest, width)
                )
            end
        end
    end

fn paint_walk{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    a: int,
    b: int,
    operation: TextPaint,
    rule: VisualRule,
    place: RowPlace,
    c: uint,
    scratch: &Buf >> _
):<1> [r:nat] int(r) = let
    val @{found = ok_a, at = off_a} = visual_rows_offset(rows, a)
    val @{found = ok_b, at = off_b} = visual_rows_offset(rows, b)
    val range: RowRange = @{start = off_a, finish = off_b}
    val @{found = ok_i, at = i} = visual_rows_find(rows, range.start)
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
in
    if not(ok_a andalso ok_b andalso ok_i) then
        0
    else if i <= count then
        (* count - i rows are left to visit; i past the count leaves none. *)
        walk(count - i, f, r, d, rows, i, range, operation, rule, place, c, scratch, 0)
    else
        0
end

(* paint_walk, and in a phase-probe build (docs/saf_cekirdek.md §9) its time as visual_paint: the
   painting of every slice, selection, band and rule passes here. *)
fn paint_rule{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    a: int,
    b: int,
    operation: TextPaint,
    rule: VisualRule,
    place: RowPlace,
    c: uint,
    scratch: &Buf >> _
):<1> [r:nat] int(r) = let
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val t0 = performance_mark()
#endif
    val width = paint_walk(f, r, d, rows, a, b, operation, rule, place, c, scratch)
#ifdef ANTHRACITE_PHASE_PROBE
#then
    val () = performance_mark_end(PERF_PHASE_VISUAL_PAINT, t0)
#endif
in
    width
end

fn paint{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    a: int,
    b: int,
    operation: TextPaint,
    place: RowPlace,
    c: uint,
    scratch: &Buf >> _
):<1> [r:nat] int(r) = paint_rule(f, r, d, rows, a, b, operation, RuleNone(), place, c, scratch)

implement visual_draw_styled(f, r, d, a, b, place, face, c, scratch) = let
    val state = doc_visual_take(d)
    val width =
        case+ state of
        | None_vt() => 0
        | Some_vt(rows) => paint(
                f,
                r,
                d,
                rows,
                a,
                b,
                PaintGlyphsOf(@{start = a, finish = b}, face),
                rows_place(place, 0),
                c,
                scratch
            )
    val () = doc_visual_put(d, state)
in
    width
end

implement visual_draw_slice(f, r, d, a, b, place, c, scratch) =
    visual_draw_styled(f, r, d, a, b, place, FaceRegular(), c, scratch)

implement visual_draw_selection(f, r, d, colx, oy, scroll, scratch) = let
    val state = doc_visual_take(d)
    val sel = doc_selection(d)
    val () =
        case+ state of
        | None_vt() => ()
        | Some_vt(rows) => let
                val+ VisualRows(t, m, l, data, n, key, plans) = rows
            in (* the painted width is not needed: a selection only draws *)
                seen_int(paint(
                    f,
                    r,
                    d,
                    rows,
                    sel.start,
                    sel.finish,
                    PaintSelection(@{start = sel.start, finish = sel.finish}, 0),
                    @{x = colx, y = oy, scroll = scroll, h = WORD16_MODULUS, down = 0},
                    col_sel(),
                    scratch
                ))
            end
in
    doc_visual_put(d, state)
end

implement visual_draw_band(f, r, d, a, b, place, offset, height, c, scratch) = let
    val state = doc_visual_take(d)
    val () =
        case+ state of
        | None_vt() => ()
        | Some_vt(rows) =>
            (* the painted width is not needed: a band only draws *)
            seen_int(paint(
                f,
                r,
                d,
                rows,
                a,
                b,
                PaintSelection(@{start = a, finish = b}, height),
                rows_place(place, offset),
                c,
                scratch
            ))
in
    doc_visual_put(d, state)
end

(* A rule of the given thickness across [a, b), placed in every row it crosses. *)
fn leaf_rule{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    place: PaintPlace,
    rule: VisualRule,
    thickness: PaintHeight,
    c: uint,
    scratch: &Buf >> _
):<1> void = let
    val state = doc_visual_take(d)
    val () =
        case+ state of
        | None_vt() => ()
        | Some_vt(rows) =>
            (* the painted width is not needed: a rule only draws *)
            seen_int(paint_rule(
                f,
                r,
                d,
                rows,
                a,
                b,
                PaintSelection(@{start = a, finish = b}, thickness),
                rule,
                rows_place(place, 0),
                c,
                scratch
            ))
in
    doc_visual_put(d, state)
end

(* Each style bit that draws a rule: no rule for a style without the bit. *)
implement visual_leaf_rules(f, r, d, a, b, place, style, scratch) = let
    val () =
        if ine(anth_iand(style, STYLE_LINK), 0) then
            leaf_rule(f, r, d, a, b, place, RuleUnder(), 1, col_link(), scratch)
        else
            ()
    val () =
        if ine(anth_iand(style, STYLE_UNDER), 0) then
            leaf_rule(f, r, d, a, b, place, RuleUnder(), 1, col_text(), scratch)
        else
            ()
    val () =
        if ine(anth_iand(style, STYLE_STRIKE), 0) then
            leaf_rule(f, r, d, a, b, place, RuleMiddle(), 1, col_muted(), scratch)
        else
            ()
in
    if ine(anth_iand(style, STYLE_ERROR), 0) then
        leaf_rule(f, r, d, a, b, place, RuleUnder(), 2, col_danger(), scratch)
    else
        ()
end
