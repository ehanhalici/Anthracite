#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"
#include "foundation/saturating.hats"

(* Type 2 CFF CharString VM and path point recording. *)
staload "data_font/raster/font_fixed.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_outline_cff.sats"
staload "data_font/raster/private/font_cff_operators.sats"
staload "data_font/raster/private/font_cff_matrix.sats"
#include "data_font/raster/private/font_outline_offset.hats"

#define CFF_OUTLINE_MAX_POINTS 3000
#define CFF_OUTLINE_MAX_ENDS 512

(* The operand stack holds at most 48 values (CffSp): the bound is in the type of the
   VM state. A charstring is a window of the face image (a CFF INDEX item) proven inside the n bytes
   of the image, and its cursor pc stays at or below its length, so every byte read is a proven
   offset. A subroutine call runs the callee's window as a nested frame (at most 16 deep): the
   caller's window and cursor are the proven ones again when the callee returns. *)
typedef CurStart = [c:int | ~1 <= c; c <= 3200] int(c)

(* The stem count ns of the state is in its type: a stem operator counts at most 24 operand pairs
   and an executed step spends one unit of the operation budget, so after k of the budget's steps
   the count is at most 24 * k and never reaches the end of an int. *)
stadef CFF_STEM_CAP = 100663296

(* The outline of a charstring in 16.16 font units: a position, or the move from one point to the
   next. *)
typedef CffPoint = @{
    x = Cff16,
    y = Cff16
}

(* The pen of cf2_glyphpath: where it is, where its contour starts, and the index of that start in
   the outline once the contour has drawn something (~1 before: a move alone records no point). *)
typedef CffPen = @{
    at = CffPoint,
    start = CffPoint,
    contour = CurStart
}

typedef CffVmOf(n:int,o:int,l:int,pc:int,ns:int) = @{
    image = int(n),
    off = int(o),
    len = int(l),
    pc = int(pc),
    sp = CffSp,
    nstems = int(ns),
    have_width = bool,
    pen = CffPen,
    stage = [r:bool] CffStage(r)
}

typedef CffVm(ns:int) = [n,o,l,pc:nat | o + l <= n; pc <= l] CffVmOf(n, o, l, pc, ns)

(* A step adds the operand pairs of one stem operator (at most 24) to the stem count. *)
typedef CffVmGrow(ns:int) =
    [n,o,l,pc,ns2:nat | o + l <= n; pc <= l; ns <= ns2; ns2 <= ns + 24] CffVmOf(n, o, l, pc, ns2)

(* A whole number of font units; one past the 16.16 range is held at its end. *)
fn fx_of_int{v:int}(v: int(v)):<> Cff16 =
    if v <= ~32768 then
        @{fx = ~2147483647 - 1}
    else if v >= 32767 then
        @{fx = 2147418112}
    else
        @{fx = v * WORD16_MODULUS}

fn cff_zero():<> Cff16 = @{fx = 0}

fn along_x(d: Cff16):<> CffPoint = @{x = d, y = cff_zero()}

fn along_y(d: Cff16):<> CffPoint = @{x = cff_zero(), y = d}

fn moved(at: CffPoint, by: CffPoint):<> CffPoint =
    @{x = @{fx = saturating_sum(at.x.fx, by.x.fx)}, y = @{fx = saturating_sum(at.y.fx, by.y.fx)}}

(* A natural 16.16 value in whole units. *)
fn units_of{w:nat | w <= 2147483648}(w: llint(w)):<> [q:nat | q <= 32768] llint(q) = let
    prval () = quotient_mul_le{w}{65536}()
in
    w / 65536LL
end

(* A coordinate as the CFF engine draws it without hints (psaux/pshints.c, cf2_glyphpath_hintPoint):
   1024 steps to a font unit, rounded half away from zero. The outline then keeps the whole units
   below it (ps_builder_add_point, x >> 10). *)
typedef CffDrawnAt = [v:int | ~33554432 <= v; v <= 33554432] int(v)

typedef CffDrawnPoint = @{
    x = CffDrawnAt,
    y = CffDrawnAt
}

fn drawn_coordinate(v: Cff16):<> CffDrawnAt =
    int_of_llint(ft_mulfix{2147483648,1024,33554432}(llint_of_any_int(v.fx), 1024LL))

fn drawn_point(p: CffPoint):<> CffDrawnPoint =
    @{x = drawn_coordinate(p.x), y = drawn_coordinate(p.y)}

fn same_drawn(a: CffDrawnPoint, b: CffDrawnPoint):<> bool = if a.x = b.x then a.y = b.y else false

(* A point beyond the 3000-point glyph limit is not recorded and a contour end beyond the
   512-entry table is not recorded: both counts stay at their capacity. *)
fn push_pt(f: !Font, p: CffDrawnPoint, tag: PointFlag):<1> void = let
    val n = font_get_point_count(f)
in
    if n < CFF_OUTLINE_MAX_POINTS then let
        val () = pt_set(f, n, ft_floor_div(p.x, 1024), ft_floor_div(p.y, 1024), tag)
    in
        font_set_point_count(f, n + 1)
    end else
        ()
end

(* The index of the open contour's start; the first line or curve records it. *)
fn contour_opened(f: !Font, pen: CffPen):<1> CurStart =
    if pen.contour >= 0 then
        pen.contour
    else let
        val n = font_get_point_count(f)
        val () = push_pt(f, drawn_point(pen.start), 1)
    in
        n
    end

(* The pen after a line: one that ends where it began, as drawn, records nothing. *)
fn line_to(f: !Font, pen: CffPen, by: CffPoint):<1> CffPen = let
    val next = moved(pen.at, by)
    val finish = drawn_point(next)
in
    if same_drawn(drawn_point(pen.at), finish) then
        @{at = next, start = pen.start, contour = pen.contour}
    else let
        val contour = contour_opened(f, pen)
        val () = push_pt(f, finish, 1)
    in
        @{at = next, start = pen.start, contour = contour}
    end
end

(* A contour of at least two points is closed by recording its end; a shorter one is dropped
   by truncating the point table back to its start (a truncation never grows the table). *)
fn record_end{p:pos | p <= POINT_LIMIT}(f: !Font, npts: int(p), nends: ContourCount):<1> void =
    if nends < CFF_OUTLINE_MAX_ENDS then let
        val () = end_set(f, nends, npts - 1)
    in
        font_set_contour_count(f, nends + 1)
    end else
        ()

fn truncate_points(f: !Font, npts: PointCount, cs: CurStart):<1> void =
    if cs < 0 then
        ()
    else if cs <= npts then
        font_set_point_count(f, cs)
    else
        ()

(* The open contour (none when the pen has drawn nothing) is closed. Its last point is left out when
   the pen came back to the start: it would be the first point again (ps_builder_close_contour).
   FreeType closes the last contour once more for each later one that draws nothing, which takes
   another point from a contour that ends in the unit it started in but not on its start; ours is
   closed once. *)
fn close_contour(f: !Font, pen: CffPen):<1> void = let
    val first = pen.contour
in
    if first < 0 then
        ()
    else let
        val npts = font_get_point_count(f)
        val nends = font_get_contour_count(f)
    in
        if npts - first < 2 then
            truncate_points(f, npts, first)
        else if not(same_drawn(drawn_point(pen.at), drawn_point(pen.start))) then
            record_end(f, npts, nends)
        else if npts - first < 3 then
            truncate_points(f, npts, first)
        else let
            val () = font_set_point_count(f, npts - 1)
        in
            record_end(f, npts - 1, nends)
        end
    end
end

fn vm_with_cursor{n,o,l,p,q,ns:nat | q <= l}(
    v: CffVmOf(n, o, l, p, ns),
    sp: CffSp,
    pc: int(q),
    pen: CffPen,
    hw: bool
):<> CffVmOf(n, o, l, q, ns) =
    @{
        image = v.image,
        off = v.off,
        len = v.len,
        pc = pc,
        sp = sp,
        nstems = v.nstems,
        have_width = hw,
        pen = pen,
        stage = v.stage
    }

(* The next byte: an operator or operand read at pc is past once its own bytes are consumed. *)
fn vm_next{n,o,l,p,ns:nat | p < l}(
    v: CffVmOf(n, o, l, p, ns),
    sp: CffSp,
    pen: CffPen,
    hw: bool
):<> CffVmOf(n, o, l, p + 1, ns) = vm_with_cursor(v, sp, offset_in(v.len, v.pc, 1), pen, hw)

(* The frame is over: the cursor moves to the end of the window. *)
fn vm_end_frame{n,o,l,p,ns:nat | p <= l}(v: CffVmOf(n, o, l, p, ns)):<> CffVmOf(n, o, l, l, ns) =
    vm_with_cursor(v, v.sp, v.len, v.pen, v.have_width)

(* A value pushed onto a full operand stack is dropped (the stack keeps its 48 values). *)
fn push_value(f: !Font, sp: CffSp, fx: Cff16):<1> CffSp =
    if sp < 48 then let
        val () = font_cff_stk_set(f, sp, fx)
    in
        sp + 1
    end else
        sp

fn vm_push_op{n,o,l,p,q,ns:nat | q <= l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    fx: Cff16,
    npc: int(q)
):<1> CffVmOf(n, o, l, q, ns) = let
    val nsp = push_value(f, v.sp, fx)
in
    vm_with_cursor(v, nsp, npc, v.pen, v.have_width)
end

fn cff_moveto{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    by: CffPoint
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val () = close_contour(f, v.pen)
    val next = moved(v.pen.at, by)
in
    vm_next(v, 0, @{at = next, start = next, contour = ~1}, true)
end

(* A cubic arc from the pen: its control points and its end, each a move from the one before. *)
fn emit_cubic(f: !Font, pen: CffPen, d1: CffPoint, d2: CffPoint, d3: CffPoint):<1> CffPen = let
    val c1 = moved(pen.at, d1)
    val c2 = moved(c1, d2)
    val finish = moved(c2, d3)
    val contour = contour_opened(f, pen)
    val () = push_pt(f, drawn_point(c1), 2)
    val () = push_pt(f, drawn_point(c2), 3)
    val () = push_pt(f, drawn_point(finish), 1)
in
    @{at = finish, start = pen.start, contour = contour}
end

(* The operands k and k + 1 of the stack as one move. *)
fn move_operands{k:nat | k < 63}(f: !Font, k: int(k)):<1> CffPoint =
    @{x = font_cff_stk_get(f, k), y = font_cff_stk_get(f, k + 1)}

(* The axis an alternating line or curve starts on; the next segment takes the other one. *)
datatype CffAxis =
      CffAlongX
    | CffAlongY

fun axis_other(axis: CffAxis):<!ntm> CffAxis =
    case+ axis of
    | CffAlongX() => CffAlongY()
    | CffAlongY() => CffAlongX()

fun run_rlineto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    pen: CffPen
):<1> CffPen =
    if rem = 0 then
        pen
    else if sp - i < 2 then
        pen
    else let
        val next = line_to(f, pen, move_operands(f, i))
    in
        run_rlineto(rem - 1, f, i + 2, sp, next)
    end

fun run_alt_lineto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    axis: CffAxis,
    pen: CffPen
):<1> CffPen =
    if rem = 0 then
        pen
    else if i >= sp then
        pen
    else let
        val d = font_cff_stk_get(f, i)
        val by =
            case+ axis of
            | CffAlongX() => along_x(d)
            | CffAlongY() => along_y(d)
        val next = line_to(f, pen, by)
    in
        run_alt_lineto(rem - 1, f, i + 1, sp, axis_other(axis), next)
    end

fun run_rrcurveto{n,i,lim:nat | lim <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    lim: int(lim),
    pen: CffPen
):<1> CffPen =
    if rem = 0 then
        pen
    else if lim - i < 6 then
        pen
    else let
        val next = emit_cubic(
            f,
            pen,
            move_operands(f, i),
            move_operands(f, i + 2),
            move_operands(f, i + 4)
        )
    in
        run_rrcurveto(rem - 1, f, i + 6, lim, next)
    end

fun run_vvcurveto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    dx1: Cff16,
    pen: CffPen
):<1> CffPen =
    if rem = 0 then
        pen
    else if sp - i < 4 then
        pen
    else let
        val next = emit_cubic(
            f,
            pen,
            @{x = dx1, y = font_cff_stk_get(f, i)},
            move_operands(f, i + 1),
            along_y(font_cff_stk_get(f, i + 3))
        )
    in
        run_vvcurveto(rem - 1, f, i + 4, sp, cff_zero(), next)
    end

fun run_hhcurveto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    dy1: Cff16,
    pen: CffPen
):<1> CffPen =
    if rem = 0 then
        pen
    else if sp - i < 4 then
        pen
    else let
        val next = emit_cubic(
            f,
            pen,
            @{x = font_cff_stk_get(f, i), y = dy1},
            move_operands(f, i + 1),
            along_x(font_cff_stk_get(f, i + 3))
        )
    in
        run_hhcurveto(rem - 1, f, i + 4, sp, cff_zero(), next)
    end

(* An alternating curve leaves along its axis and arrives along the other one; the operands i to
   i + 3 are its moves, extra the move across the arrival. *)
fn emit_alt_cubic{i:nat | i + 4 <= 48}(
    f: !Font,
    axis: CffAxis,
    pen: CffPen,
    i: int(i),
    extra: Cff16
):<1> CffPen = let
    val leave = font_cff_stk_get(f, i)
    val middle = move_operands(f, i + 1)
    val arrive = font_cff_stk_get(f, i + 3)
in
    case+ axis of
    | CffAlongY() => emit_cubic(f, pen, along_y(leave), middle, @{x = arrive, y = extra})
    | CffAlongX() => emit_cubic(f, pen, along_x(leave), middle, @{x = extra, y = arrive})
end

(* The optional fifth operand of an alternating curve is the last stack value. *)
fn alt_extra{i,sp:nat | i + 4 <= sp; sp <= 48}(f: !Font, i: int(i), sp: int(sp)):<1> Cff16 =
    if sp - i = 5 then
        font_cff_stk_get(f, i + 4)
    else
        cff_zero()

fun run_alt_curveto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    axis: CffAxis,
    pen: CffPen
):<1> CffPen =
    if rem = 0 then
        pen
    else if sp - i < 4 then
        pen
    else let
        val has_extra = (sp - i = 5)
        val extra = alt_extra(f, i, sp)
        val next = emit_alt_cubic(f, axis, pen, i, extra)
    in
        if has_extra then
            run_alt_curveto(rem - 1, f, i + 5, sp, axis_other(axis), next)
        else
            run_alt_curveto(rem - 1, f, i + 4, sp, axis_other(axis), next)
    end

fn run_rcurveline_at{n,o,l,p,sp,ns:nat | p < l; 2 <= sp; sp <= 48}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    sp: int(sp)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val clim = sp - 2
    val curved = run_rrcurveto(sp, f, 0, clim, v.pen)
    val next = run_rlineto(1, f, clim, sp, curved)
in
    vm_next(v, 0, next, v.have_width)
end

fn run_rcurveline{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val sp = v.sp
in
    if sp < 2 then
        vm_next(v, 0, v.pen, v.have_width)
    else
        run_rcurveline_at(f, v, sp)
end

fn run_rlinecurve_at{n,o,l,p,sp,ns:nat | p < l; 6 <= sp; sp <= 48}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    sp: int(sp)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val llim = sp - 6
    val lined = run_rlineto(sp, f, 0, llim, v.pen)
    val next = run_rrcurveto(1, f, llim, sp, lined)
in
    vm_next(v, 0, next, v.have_width)
end

fn run_rlinecurve{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val sp = v.sp
in
    if sp < 6 then
        vm_next(v, 0, v.pen, v.have_width)
    else
        run_rlinecurve_at(f, v, sp)
end

fn run_flex_pair(
    f: !Font,
    pen: CffPen,
    d1: CffPoint,
    d2: CffPoint,
    d3: CffPoint,
    d4: CffPoint,
    d5: CffPoint,
    d6: CffPoint
):<1> CffPen = emit_cubic(f, emit_cubic(f, pen, d1, d2, d3), d4, d5, d6)

fn sk64{k:nat | k < 64}(f: !Font, k: int(k)):<1> [r:int | I32_MIN <= r; r <= I32_MAX] llint(r) =
    llint_of_any_int((font_cff_stk_get(f, k)).fx)

(* Five operands added exactly: the sum stays far inside 64 bits. *)
fn sum_five{a,b,c,d,e:nat | a < 64; b < 64; c < 64; d < 64; e < 64}(
    f: !Font,
    a: int(a),
    b: int(b),
    c: int(c),
    d: int(d),
    e: int(e)
):<1> [t:int | ~10737418240 <= t; t <= 10737418240] llint(t) =
    llint_add(
        llint_add(sk64(f, a), sk64(f, b)),
        llint_add(sk64(f, c), llint_add(sk64(f, d), sk64(f, e)))
    )

fn abs_llint{a:int | ~10737418240 <= a; a <= 10737418240}(
    x: llint(a)
):<> [v:nat | v <= 10737418240] llint(v) = if x >= 0LL then x else llint_sub(0LL, x)

(* The move that undoes a sum of moves, held to the 16.16 range. *)
fn fx_negated{a:int | ~10737418240 <= a; a <= 10737418240}(a: llint(a)):<> Cff16 =
    @{fx = i32_clamped(llint_sub(0LL, a))}

(* The two-byte flex operators: the operator byte and its escape byte both lie in the window. *)
fn run_flex1{n,o,l,p,ns:nat | p + 2 <= l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 2, ns) =
    if v.sp < 11 then
        vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), v.pen, v.have_width)
    else let
        val sdx = sum_five(f, 0, 2, 4, 6, 8)
        val sdy = sum_five(f, 1, 3, 5, 7, 9)
        val last = font_cff_stk_get(f, 10)
        val horizontal = abs_llint(sdx) > abs_llint(sdy)
        val d6 = (
            if horizontal then
                @{x = last, y = fx_negated(sdy)}
            else
                @{x = fx_negated(sdx), y = last}
        ): CffPoint
        val next = run_flex_pair(
            f,
            v.pen,
            move_operands(f, 0),
            move_operands(f, 2),
            move_operands(f, 4),
            move_operands(f, 6),
            move_operands(f, 8),
            d6
        )
    in
        vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), next, v.have_width)
    end

(* An operator that draws nothing left the stack and the stage as r says. *)
fn vm_operated{n,o,l,p,ns:nat | o + l <= n; p + 2 <= l}(
    v: CffVmOf(n, o, l, p, ns),
    r: CffOperated
):<> CffVmOf(n, o, l, p + 2, ns) =
    @{
        image = v.image,
        off = v.off,
        len = v.len,
        pc = offset_in(v.len, v.pc, 2),
        sp = r.sp,
        nstems = v.nstems,
        have_width = v.have_width,
        pen = v.pen,
        stage = r.stage
    }

fn run_op2{n,o,l,p,ns:nat | o + l <= n; p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmGrow(ns) =
    if v.len - v.pc < 2 then
        @{
            image = v.image,
            off = v.off,
            len = v.len,
            pc = v.len,
            sp = 0,
            nstems = v.nstems,
            have_width = v.have_width,
            pen = v.pen,
            stage = CffDrawn()
        }
    else let
        val op2 = file_u8_at(f, v.image, offset_in(v.image, offset_in(v.image, v.off, v.pc), 1))
    in
        if op2 = 35 && v.sp >= 12 then let
            val next = run_flex_pair(
                f,
                v.pen,
                move_operands(f, 0),
                move_operands(f, 2),
                move_operands(f, 4),
                move_operands(f, 6),
                move_operands(f, 8),
                move_operands(f, 10)
            )
        in
            vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), next, v.have_width)
        end else if op2 = 34 && v.sp >= 7 then let
            val next = run_flex_pair(
                f,
                v.pen,
                along_x(font_cff_stk_get(f, 0)),
                move_operands(f, 1),
                along_x(font_cff_stk_get(f, 3)),
                along_x(font_cff_stk_get(f, 4)),
                @{x = font_cff_stk_get(f, 5), y = fx_negated(sk64(f, 2))},
                along_x(font_cff_stk_get(f, 6))
            )
        in
            vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), next, v.have_width)
        end else if op2 = 36 && v.sp >= 9 then let
            val back = fx_negated(llint_add(sk64(f, 1), llint_add(sk64(f, 3), sk64(f, 7))))
            val next = run_flex_pair(
                f,
                v.pen,
                move_operands(f, 0),
                move_operands(f, 2),
                along_x(font_cff_stk_get(f, 4)),
                along_x(font_cff_stk_get(f, 5)),
                move_operands(f, 6),
                @{x = font_cff_stk_get(f, 8), y = back}
            )
        in
            vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), next, v.have_width)
        end else if op2 = 37 then
            run_flex1(f, v)
        else
            vm_operated(v, cff_operate(f, op2, v.sp))
    end

(* The cursor after a hint-mask: past the operator and its mask bytes, or the end of the window
   when the mask runs past it (the charstring is over). *)
fn pc_after_mask{l,p,m:nat | p < l}(
    l: int(l),
    p: int(p),
    mbytes: int(m)
):<> [q:nat | q <= l] int(q) =
    if mbytes > (l - p) - 1 then
        l
    else
        offset_in(l, offset_in(l, p, 1), mbytes)

(* A hint mask holds one bit per stem. *)
fn mask_bytes{s:nat | s <= CFF_STEM_CAP}(stems: int(s)):<> [m:nat] int(m) = (stems + 7) / 8

(* The stem operators clear the operand stack and count its operand pairs as stems; the cursor
   is past the operator and, for a hint mask, past its mask bytes (npc). *)
fn vm_stems_at{n,o,l,p,q,ns,nst:nat | o + l <= n; q <= l; ns <= nst; nst <= ns + 24}(
    v: CffVmOf(n, o, l, p, ns),
    nst: int(nst),
    npc: int(q)
):<> CffVmGrow(ns) =
    @{
        image = v.image,
        off = v.off,
        len = v.len,
        pc = npc,
        sp = 0,
        nstems = nst,
        have_width = true,
        pen = v.pen,
        stage = CffRunning()
    }

(* The stems counted so far plus the operand pairs on the stack (at most 24): the allowance of
   the step that counts them. *)
fn stems_after{n,o,l,p,ns:nat | ns + 24 <= CFF_STEM_CAP}(
    v: CffVmOf(n, o, l, p, ns)
):<> [nst:nat | ns <= nst; nst <= ns + 24] int(nst) = v.nstems + v.sp / 2

fn vm_stems{n,o,l,p,ns:nat | o + l <= n; p < l; ns + 24 <= CFF_STEM_CAP}(
    v: CffVmOf(n, o, l, p, ns)
):<> CffVmGrow(ns) = vm_stems_at(v, stems_after(v), offset_in(v.len, v.pc, 1))

fn vm_hintmask{n,o,l,p,ns:nat | o + l <= n; p < l; ns + 24 <= CFF_STEM_CAP}(
    v: CffVmOf(n, o, l, p, ns)
):<> CffVmGrow(ns) = let
    val nst = stems_after(v)
in
    vm_stems_at(v, nst, pc_after_mask(v.len, v.pc, mask_bytes(nst)))
end

(* With an odd operand count the first operand of vv/hh curves is the extra leading delta. *)
fn odd_start(sp: CffSp):<> [i:nat | i <= 1] int(i) = if sp % 4 = 1 then 1 else 0

fn vm_vvcurve{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    sp: CffSp
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val start_i = odd_start(sp)
    val dx1 =
        if start_i = 1 then
            font_cff_stk_get(f, 0)
        else
            cff_zero()
    val next = run_vvcurveto(sp, f, start_i, sp, dx1, v.pen)
in
    vm_next(v, 0, next, v.have_width)
end

fn vm_hhcurve{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    sp: CffSp
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val start_i = odd_start(sp)
    val dy1 =
        if start_i = 1 then
            font_cff_stk_get(f, 0)
        else
            cff_zero()
    val next = run_hhcurveto(sp, f, start_i, sp, dy1, v.pen)
in
    vm_next(v, 0, next, v.have_width)
end

fn vm_curve_or_line{n,o,l,p,b0,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    b0: int(b0)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val sp = v.sp
in
    if b0 = 5 then let
        val next = run_rlineto(sp, f, 0, sp, v.pen)
    in
        vm_next(v, 0, next, v.have_width)
    end else if b0 = 6 then let
        val next = run_alt_lineto(sp, f, 0, sp, CffAlongX(), v.pen)
    in
        vm_next(v, 0, next, v.have_width)
    end else if b0 = 7 then let
        val next = run_alt_lineto(sp, f, 0, sp, CffAlongY(), v.pen)
    in
        vm_next(v, 0, next, v.have_width)
    end else if b0 = 8 then let
        val next = run_rrcurveto(sp, f, 0, sp, v.pen)
    in
        vm_next(v, 0, next, v.have_width)
    end else if b0 = 24 then
        run_rcurveline(f, v)
    else if b0 = 25 then
        run_rlinecurve(f, v)
    else if b0 = 26 then
        vm_vvcurve(f, v, sp)
    else if b0 = 27 then
        vm_hhcurve(f, v, sp)
    else if b0 = 30 || b0 = 31 then let
        val axis = if b0 = 30 then CffAlongY() else CffAlongX()
        val next = run_alt_curveto(sp, f, 0, sp, axis, v.pen)
    in
        vm_next(v, 0, next, v.have_width)
    end else
        vm_next(v, 0, v.pen, v.have_width)
end

(* The first operand of a moveto is skipped when it is the leading width. *)
fn arg_base(have_width: bool, sp: CffSp, threshold: CffSp):<1> [b:nat | b <= 1] int(b) =
    if not(have_width) andalso sp > threshold then
        1
    else
        0

fn vm_moveto_xy{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) =
    if v.sp < 2 then
        vm_next(v, 0, v.pen, true)
    else let
        val b = arg_base(v.have_width, v.sp, 2)
    in
        cff_moveto(f, v, move_operands(f, b))
    end

fn vm_moveto_x{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) =
    if v.sp < 1 then
        vm_next(v, 0, v.pen, true)
    else let
        val b = arg_base(v.have_width, v.sp, 1)
    in
        cff_moveto(f, v, along_x(font_cff_stk_get(f, b)))
    end

fn vm_moveto_y{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) =
    if v.sp < 1 then
        vm_next(v, 0, v.pen, true)
    else let
        val b = arg_base(v.have_width, v.sp, 1)
    in
        cff_moveto(f, v, along_y(font_cff_stk_get(f, b)))
    end

(* The operators other than the subroutine calls, which run a frame of their own (cff_call). *)
fn vm_step_op{n,o,l,p,b0,ns:nat | o + l <= n; p < l; ns + 24 <= CFF_STEM_CAP}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    b0: int(b0)
):<1> CffVmGrow(ns) =
    if b0 = 1 || b0 = 3 || b0 = 18 || b0 = 23 then
        vm_stems(v)
    else if b0 = 19 || b0 = 20 then
        vm_hintmask(v)
    else if b0 = 11 then
        vm_end_frame(v)
    else if b0 = 12 then
        run_op2(f, v)
    else if b0 = 14 then let
        val () = close_contour(f, v.pen)
    in
        @{
            image = v.image,
            off = v.off,
            len = v.len,
            pc = v.len,
            sp = 0,
            nstems = v.nstems,
            have_width = true,
            pen = v.pen,
            stage = CffDrawn()
        }
    end else if b0 = 21 then
        vm_moveto_xy(f, v)
    else if b0 = 22 then
        vm_moveto_x(f, v)
    else if b0 = 4 then
        vm_moveto_y(f, v)
    else
        vm_curve_or_line(f, v, b0)

(* One operand or operator at the cursor (pc < len): the bytes it needs are compared with the
   bytes left in the window once, a truncated one ends the frame. *)
fn vm_step_byte{n,o,l,p,b0,ns:nat | o + l <= n; p < l; b0 < 256; ns + 24 <= CFF_STEM_CAP}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    b0: int(b0)
):<1> CffVmGrow(ns) = let
    val at = offset_in(v.image, v.off, v.pc)
in
    if b0 = 28 then (
        if v.len - v.pc < 3 then
            vm_end_frame(v)
        else
            vm_push_op(
                f,
                v,
                fx_of_int(file_i16_at(f, v.image, offset_in(v.image, at, 1))),
                offset_in(v.len, v.pc, 3)
            )
    ) else if b0 = 255 then (
        if v.len - v.pc < 5 then
            vm_end_frame(v)
        else
            vm_push_op(
                f,
                v,
                font_cff_i32_at(f, v.image, offset_in(v.image, at, 1)),
                offset_in(v.len, v.pc, 5)
            )
    ) else if b0 >= 32 && b0 <= 246 then
        vm_push_op(f, v, fx_of_int(b0 - 139), offset_in(v.len, v.pc, 1))
    else if b0 >= 247 && b0 <= 250 then (
        if v.len - v.pc < 2 then
            vm_end_frame(v)
        else let
            val num = (b0 - 247) * 256 + file_u8_at(f, v.image, offset_in(v.image, at, 1)) + 108
        in
            vm_push_op(f, v, fx_of_int(num), offset_in(v.len, v.pc, 2))
        end
    ) else if b0 >= 251 && b0 <= 254 then (
        if v.len - v.pc < 2 then
            vm_end_frame(v)
        else let
            val num =
                0 - ((b0 - 251) * 256 + file_u8_at(f, v.image, offset_in(v.image, at, 1))) - 108
        in
            vm_push_op(f, v, fx_of_int(num), offset_in(v.len, v.pc, 2))
        end
    ) else
        vm_step_op(f, v, b0)
end

(* The caller continues past its call operator with the callee's operand stack, point and hint
   state: the callee is a different window, the caller's is the one that was proven. *)
fn vm_resume{n,o,l,p,ns,ns1:nat | p < l}(
    caller: CffVmOf(n, o, l, p, ns),
    callee: CffVm(ns1)
):<> CffVmOf(n, o, l, p + 1, ns1) =
    @{
        image = caller.image,
        off = caller.off,
        len = caller.len,
        pc = offset_in(caller.len, caller.pc, 1),
        sp = callee.sp,
        nstems = callee.nstems,
        have_width = callee.have_width,
        pen = callee.pen,
        stage = callee.stage
    }

(* The frames of the callers of the running subroutine, innermost first: its length is the call
   depth (at most 16), and each frame is the caller's proven window with its cursor at the call
   operator. They are freed when the glyph is over, whichever way it ends. *)
datavtype CffCallers(d:int) =
    | CffNoCaller(0)
    | {d:nat}{n,o,l,p,ns:nat | o + l <= n; p < l} CffCaller(d + 1) of (
          CffVmOf(n, o, l, p, ns),
          CffCallers(d)
      )

fun cff_free{d:nat} .<d>. (callers: CffCallers(d)):<> void =
    case+ callers of
    | ~CffNoCaller() => ()
    | ~CffCaller(_, rest) => cff_free(rest)

(* Execution budget for untrusted charstring programs: every executed step (operand push,
   operator or frame end) spends one unit; the budget is the termination metric and an exhausted
   budget rejects the glyph (the call frames are freed). *)
#define CFF_OPERATION_BUDGET 4194304

(* The biased-index operand of a subroutine call: the integer part of the top stack value. *)
fn call_operand{s:int | 1 <= s; s <= 48}(
    f: !Font,
    sp: int(s)
):<1> [o:int | ~32768 <= o; o <= 32768] int(o) = let
    val w = sk64(f, sp - 1)
in
    if w >= 0LL then
        int_of_llint(units_of(w))
    else
        int_of_llint(0LL - units_of(0LL - w))
end

(* The program is over: the frames of its callers go. *)
fn cff_over{d:nat}(callers: CffCallers(d), stage: CffStage(false)):<1> CffStage(false) = let
    val () = cff_free(callers)
in
    stage
end

(* The charstring runs as one loop over tail calls; subrs are the glyph's subroutine INDEXes, found
   once for the glyph. The answer is the stage it is over in: the glyph is drawn (endchar or the end
   of the outermost window), or an operator or the spent budget refused it. *)
fun cff_run{d,k,ns:nat | d <= 16; ns + 24 * k <= CFF_STEM_CAP} .<k,0>. (
    budget: int(k),
    depth: int(d),
    callers: CffCallers(d),
    f: !Font,
    subrs: SfntCffSubrs,
    v: CffVm(ns)
):<1> CffStage(false) =
    case+ v.stage of
    | CffRunning() =>
        if budget = 0 then
            cff_over(callers, CffOverBudget())
        else if v.pc >= v.len then
            cff_return(budget - 1, depth, callers, f, subrs, v)
        else let
            val b0 = file_u8_at(f, v.image, offset_in(v.image, v.off, v.pc))
        in
            if b0 = 10 then
                cff_callsubr(budget - 1, depth, callers, f, subrs, v)
            else if b0 = 29 then
                cff_callgsubr(budget - 1, depth, callers, f, subrs, v)
            else
                cff_run(budget - 1, depth, callers, f, subrs, vm_step_byte(f, v, b0))
        end
    | CffDrawn() => cff_over(callers, CffDrawn())
    | CffOverBudget() => cff_over(callers, CffOverBudget())
    | CffOperandRefused() => cff_over(callers, CffOperandRefused())
    | CffOperatorRefused() => cff_over(callers, CffOperatorRefused())

(* The end of a window: a subroutine returns to its caller (the caller's cursor moves past its call
   operator, the operand stack, point and hint state are the callee's); the end of the outermost
   window ends the glyph, closing the open contour. *)
and cff_return{d,k,ns:nat | d <= 16; ns + 24 * k <= CFF_STEM_CAP} .<k,1>. (
    budget: int(k),
    depth: int(d),
    callers: CffCallers(d),
    f: !Font,
    subrs: SfntCffSubrs,
    v: CffVm(ns)
):<1> CffStage(false) =
    case+ callers of
    | ~CffNoCaller() => let
            val () = close_contour(f, v.pen)
        in
            CffDrawn()
        end
    | ~CffCaller(saved, rest) => cff_run(budget, depth - 1, rest, f, subrs, vm_resume(saved, v))

(* A call with an empty operand stack or a full call stack is dropped (the stack is cleared). *)
and cff_call_dropped
    {d,k,n,o,l,p,ns:nat | d <= 16; o + l <= n; p < l; ns + 24 * k <= CFF_STEM_CAP}
    .<k,1>.
(
    budget: int(k),
    depth: int(d),
    callers: CffCallers(d),
    f: !Font,
    subrs: SfntCffSubrs,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffStage(false) =
    cff_run(budget, depth, callers, f, subrs, vm_next(v, 0, v.pen, v.have_width))

(* callsubr: the operand names a local subroutine of the glyph (the bias is added by the face). *)
and cff_callsubr
    {d,k,n,o,l,p,ns:nat | d <= 16; o + l <= n; p < l; ns + 24 * k <= CFF_STEM_CAP}
    .<k,2>.
(
    budget: int(k),
    depth: int(d),
    callers: CffCallers(d),
    f: !Font,
    subrs: SfntCffSubrs,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffStage(false) = let
    val sp = v.sp
in
    if sp <= 0 then
        cff_call_dropped(budget, depth, callers, f, subrs, v)
    else if depth >= 16 then
        cff_call_dropped(budget, depth, callers, f, subrs, v)
    else
        cff_enter(
            budget,
            depth,
            callers,
            f,
            subrs,
            v,
            sp - 1,
            font_cff_lsubr(f, subrs, call_operand(f, sp))
        )
end

(* callgsubr: the operand names a global subroutine of the face. *)
and cff_callgsubr
    {d,k,n,o,l,p,ns:nat | d <= 16; o + l <= n; p < l; ns + 24 * k <= CFF_STEM_CAP}
    .<k,2>.
(
    budget: int(k),
    depth: int(d),
    callers: CffCallers(d),
    f: !Font,
    subrs: SfntCffSubrs,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffStage(false) = let
    val sp = v.sp
in
    if sp <= 0 then
        cff_call_dropped(budget, depth, callers, f, subrs, v)
    else if depth >= 16 then
        cff_call_dropped(budget, depth, callers, f, subrs, v)
    else
        cff_enter(
            budget,
            depth,
            callers,
            f,
            subrs,
            v,
            sp - 1,
            font_cff_gsubr(f, subrs, call_operand(f, sp))
        )
end

(* The named subroutine window runs below this frame with the operand popped (nsp); a missing
   subroutine drops the operator. *)
and cff_enter
    {d,k,n,o,l,p,ns,s:nat | d < 16; o + l <= n; p < l; s < 48; ns + 24 * k <= CFF_STEM_CAP}
    .<k,1>.
(
    budget: int(k),
    depth: int(d),
    callers: CffCallers(d),
    f: !Font,
    subrs: SfntCffSubrs,
    v: CffVmOf(n, o, l, p, ns),
    nsp: int(s),
    win: SfntWindowSlot
):<1> CffStage(false) =
    if not(win.present) then
        cff_run(budget, depth, callers, f, subrs, vm_next(v, nsp, v.pen, v.have_width))
    else let
        val callee = @{
            image = win.image,
            off = win.offset,
            len = win.length,
            pc = 0,
            sp = nsp,
            nstems = v.nstems,
            have_width = v.have_width,
            pen = v.pen,
            stage = CffRunning()
        }: CffVm(ns)
    in
        cff_run(budget, depth + 1, CffCaller(v, callers), f, subrs, callee)
    end

implement cff_outline_refused(f, reason) = let
    val () =
        println!("event=font_outline_cff status=rejected reason=", reason, " fallback=empty_glyph")
    val () = font_set_point_count(f, 0)
in
    font_set_contour_count(f, 0)
end

(* The outline of glyph gid in whole font units. *)
fn cff_points{g:nat}(f: !Font, gid: int(g)):<1> void = let
    val () = font_set_point_count(f, 0)
    val () = font_set_contour_count(f, 0)
    val () = cff_transient_clear(f)
    val win = font_cff_glyph_window(f, gid)
in
    if not(win.present) then
        ()
    else let
        val origin = along_x(cff_zero())
        val v0 = @{
            image = win.image,
            off = win.offset,
            len = win.length,
            pc = 0,
            sp = 0,
            nstems = 0,
            have_width = false,
            pen = @{at = origin, start = origin, contour = ~1},
            stage = CffRunning()
        }: CffVm(0)
        val subrs = font_cff_glyph_subrs(f, gid)
    in
        case+ cff_run(CFF_OPERATION_BUDGET, 0, CffNoCaller(), f, subrs, v0) of
        | CffDrawn() => ()
        | CffOverBudget() => cff_outline_refused(f, "operation_budget")
        | CffOperandRefused() => cff_outline_refused(f, "operand")
        | CffOperatorRefused() => cff_outline_refused(f, "operator")
    end
end

implement load_cff_outline(f, gid, scale) = let
    val () = cff_points(f, gid)
in
    cff_place_glyph(f, gid, scale)
end
