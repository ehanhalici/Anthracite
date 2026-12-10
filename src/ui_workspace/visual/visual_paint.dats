#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "mem.sats"
staload "core_runtime/performance.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_paint.sats"
staload "data_font/resources/font_paint.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "ui_workspace/visual/visual_paint.sats"
staload "ui_workspace/visual/visual_plan.sats"
staload "ui_workspace/visual/visual_decor.sats"
staload "data_ast/syntax/ast.sats"

(* Where a rule sits in each visual row it crosses. Rows of a heading are taller than the body
   line, so the place follows the row's own baseline: an underline lies the body's distance
   below it (on a body row exactly where the body line puts it, 2 pixels above the line end),
   a strike line crosses the row's middle. Glyph paints carry no rule. Row fields and key metrics
   are plain ints of the row table (visual_rows.sats): their sums stay the checked ones. *)
(* Nullary constructors only: the rule is an unboxed word (a non-linear Some box would be allocated per call and never freed). *)
datatype VisualRule =
      RuleNone
    | RuleUnder
    | RuleMiddle

fun rule_offset(rule: VisualRule, row: VisualRow, body: VisualKey): int =
    case+ rule of
    | RuleNone() => 0
    | RuleUnder() => g0int_sub(g0int_sub(g0int_add(row.ascent, body.height), 2), body.ascent)
    | RuleMiddle() => half(row.height)

(* A rule on a row at least half again the body size (a large heading) is one pixel thicker. *)
fun thicker(height: int, row: VisualRow, body: VisualKey): int =
    if row.px < g0int_add(body.px, half(body.px)) then
        height
    else
        g0int_add(height, 1)

fun rule_height(rule: VisualRule, height: int, row: VisualRow, body: VisualKey): int =
    case+ rule of
    | RuleNone() => height
    | RuleUnder() => thicker(height, row, body)
    | RuleMiddle() => thicker(height, row, body)

fun fixed_row{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    i: int,
    range: TextRange,
    paint: TextPaint,
    rule: VisualRule,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    c: uint,
    scratch: &Buf >> _
): [w:nat] int(w) = let
    val () = performance_note(PERF_PAINT_ROWS, 1)
    val @(ok, row) = visual_rows_at(rows, i)
in
    if not(ok) then
        0
    else let
        val a = imax(range.start, row.start)
        val b = imin(range.finish, row.finish)
        val selected: TextRange = @{start = isub(a, row.start), finish = isub(b, row.start)}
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
            weight = paint.weight
        }
        val y = isub(
            iadd(oy, iadd(doc_line_y(d, row.line), iadd(row.top, imul(row.ordinal, row.height)))),
            scroll
        )
        val y = g0int_add(y, rule_offset(rule, row, body))
    in
        if ilt(a, b) then
            visual_plan_paint(f, r, rows, i, operation, colx, y, c, scratch)
        else
            0
    end
end

fun row_paint{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    i: int,
    range: TextRange,
    paint: TextPaint,
    rule: VisualRule,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    c: uint,
    scratch: &Buf >> _
): [w:nat] int(w) = let
    val @(ok, row) = visual_rows_at(rows, i)
in
    if not(ok) then
        0
    else let
        val old = font_get_px(f)
        val () = font_set_px_val(f, row.px)
        val result =
            fixed_row(f, r, d, rows, i, range, paint, rule, colx, oy, scroll, lh, c, scratch)
        val () = font_set_px_val(f, old)
    in
        result
    end
end

fun wider{a,b:nat}(a: int(a), b: int(b)): [r:nat] int(r) = if ige(a, b) then a else b

(* widest: the widest row painted so far (rows paint left to right from 0). left = rows still to visit. *)
fun walk{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    i: int,
    range: TextRange,
    paint: TextPaint,
    rule: VisualRule,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    ph: int,
    c: uint,
    scratch: &Buf >> _,
    widest: [w:nat] int(w)
): [r:nat] int(r) =
    if left = 0 then
        widest
    else let
        val @(ok, row) = visual_rows_at(rows, i)
    in
        if not(ok) then
            widest
        else let
            val y = isub(
                iadd(
                    oy,
                    iadd(doc_line_y(d, row.line), iadd(row.top, imul(row.ordinal, row.height)))
                ),
                scroll
            )
        in
            if ige(row.start, range.finish) orelse igt(y, iadd(oy, ph)) then
                widest
            else let
                (* a hidden line (no height) or a row outside the view paints nothing *)
                val width = (
                    if ile(doc_line_step(d, row.line), 0)
                        orelse ilt(iadd(y, row.height), oy)
                        orelse igt(y, iadd(oy, ph))
                    then
                        0
                    else
                        row_paint(
                            f,
                            r,
                            d,
                            rows,
                            i,
                            range,
                            paint,
                            rule,
                            colx,
                            oy,
                            scroll,
                            lh,
                            c,
                            scratch
                        )
                ): [w:nat] int(w)
            in
                walk(
                    left - 1,
                    f,
                    r,
                    d,
                    rows,
                    iadd(i, 1),
                    range,
                    paint,
                    rule,
                    colx,
                    oy,
                    scroll,
                    lh,
                    ph,
                    c,
                    scratch,
                    wider(widest, width)
                )
            end
        end
    end

fun paint_rule{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    a: int,
    b: int,
    operation: TextPaint,
    rule: VisualRule,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    ph: int,
    c: uint,
    scratch: &Buf >> _
): [r:nat] int(r) = let
    val @(ok_a, off_a) = visual_rows_offset(rows, a)
    val @(ok_b, off_b) = visual_rows_offset(rows, b)
    val range: TextRange = @{start = off_a, finish = off_b}
    val @(ok_i, i) = visual_rows_find(rows, range.start)
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
    (* count - i rows are left to visit; i past the count leaves none. *)
    val left = airlock_int(isub(count, i))
in
    if not(ok_a andalso ok_b andalso ok_i) then
        0
    else if left >= 0 then
        walk(
            left,
            f,
            r,
            d,
            rows,
            i,
            range,
            operation,
            rule,
            colx,
            oy,
            scroll,
            lh,
            ph,
            c,
            scratch,
            0
        )
    else
        0
end

fun paint{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    a: int,
    b: int,
    operation: TextPaint,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    ph: int,
    c: uint,
    scratch: &Buf >> _
): [r:nat] int(r) =
    paint_rule(f, r, d, rows, a, b, operation, RuleNone(), colx, oy, scroll, lh, ph, c, scratch)

implement visual_draw_weighted(f, r, d, a, b, colx, oy, scroll, lh, ph, weight, c, scratch) = let
    val t0 = performance_mark()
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
                PaintGlyphsOf(@{start = a, finish = b}, weight),
                colx,
                oy,
                scroll,
                lh,
                ph,
                c,
                scratch
            )
    val () = doc_visual_put(d, state)
    val () = performance_mark_end(PERF_PHASE_VISUAL_PAINT, t0)
in
    width
end

implement visual_draw_slice(f, r, d, a, b, colx, oy, scroll, lh, ph, c, scratch) =
    visual_draw_weighted(f, r, d, a, b, colx, oy, scroll, lh, ph, WeightRegular(), c, scratch)

implement visual_draw_selection(f, r, d, colx, oy, scroll, lh, scratch) = let
    val t0 = performance_mark()
    val state = doc_visual_take(d)
    val a = imin(doc_caret(d), doc_anchor(d))
    val b = imax(doc_caret(d), doc_anchor(d))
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
                    a,
                    b,
                    PaintSelection(@{start = a, finish = b}, 0),
                    colx,
                    oy,
                    scroll,
                    key.height,
                    WORD16_MODULUS,
                    col_sel(),
                    scratch
                ))
            end
    val () = doc_visual_put(d, state)
in
    performance_mark_end(PERF_PHASE_VISUAL_PAINT, t0)
end

implement visual_draw_band(
    f,
    r,
    d,
    a,
    b,
    colx,
    oy,
    scroll,
    lh,
    ph,
    offset,
    height,
    c,
    scratch
) = let
    val t0 = performance_mark()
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
                colx,
                iadd(oy, offset),
                scroll,
                lh,
                ph,
                c,
                scratch
            ))
    val () = doc_visual_put(d, state)
in
    performance_mark_end(PERF_PHASE_VISUAL_PAINT, t0)
end

(* A rule of the given thickness across [a, b), placed in every row it crosses. *)
fun leaf_rule{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    a: int,
    b: int,
    colx: int,
    oy: int,
    scroll: int,
    lh: int,
    ph: int,
    rule: VisualRule,
    thickness: int,
    c: uint,
    scratch: &Buf >> _
): void = let
    val t0 = performance_mark()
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
                colx,
                oy,
                scroll,
                lh,
                ph,
                c,
                scratch
            ))
    val () = doc_visual_put(d, state)
in
    performance_mark_end(PERF_PHASE_VISUAL_PAINT, t0)
end

(* Each style bit that draws a rule: no rule for a style without the bit. *)
implement visual_leaf_rules(f, r, d, a, b, colx, oy, scroll, lh, ph, style, scratch) = let
    val () =
        if ine(anth_iand(style, STYLE_LINK), 0) then
            leaf_rule(f, r, d, a, b, colx, oy, scroll, lh, ph, RuleUnder(), 1, col_link(), scratch)
        else
            ()
    val () =
        if ine(anth_iand(style, STYLE_UNDER), 0) then
            leaf_rule(f, r, d, a, b, colx, oy, scroll, lh, ph, RuleUnder(), 1, col_text(), scratch)
        else
            ()
    val () =
        if ine(anth_iand(style, STYLE_STRIKE), 0) then
            leaf_rule(
                f,
                r,
                d,
                a,
                b,
                colx,
                oy,
                scroll,
                lh,
                ph,
                RuleMiddle(),
                1,
                col_muted(),
                scratch
            )
        else
            ()
in
    if ine(anth_iand(style, STYLE_ERROR), 0) then
        leaf_rule(f, r, d, a, b, colx, oy, scroll, lh, ph, RuleUnder(), 2, col_danger(), scratch)
    else
        ()
end
