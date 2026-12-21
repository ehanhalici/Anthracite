#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "core_render/gl.sats"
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
#include "data_font/raster/private/font_outline_offset.hats"

#define CFF_OUTLINE_MAX_POINTS 3000
#define CFF_OUTLINE_MAX_ENDS 512

(* The operand stack holds at most 48 values (of its 64 words): the bound is in the type of the
   VM state. A charstring is a window of the face image (a CFF INDEX item) proven inside the n bytes
   of the image, and its cursor pc stays at or below its length, so every byte read is a proven
   offset. A subroutine call runs the callee's window as a nested frame (at most 16 deep): the
   caller's window and cursor are the proven ones again when the callee returns. *)
typedef CffSp = [s:nat | s <= 48] int(s)
typedef CurStart = [c:int | ~1 <= c; c <= 3200] int(c)

(* The stem count ns of the state is in its type: a stem operator counts at most 24 operand pairs
   and an executed step spends one unit of the operation budget, so after k of the budget's steps
   the count is at most 24 * k and never reaches the end of an int. *)
stadef CFF_STEM_CAP = 100663296

typedef CffVmOf(n:int,o:int,l:int,pc:int,ns:int) = @{
    image = int(n),
    off = int(o),
    len = int(l),
    pc = int(pc),
    sp = CffSp,
    nstems = int(ns),
    have_width = bool,
    x16 = int,
    y16 = int,
    cur_start = CurStart,
    done = bool
}

typedef CffVm(ns:int) = [n,o,l,pc:nat | o + l <= n; pc <= l] CffVmOf(n, o, l, pc, ns)

(* A step adds the operand pairs of one stem operator (at most 24) to the stem count. *)
typedef CffVmGrow(ns:int) =
    [n,o,l,pc,ns2:nat | o + l <= n; pc <= l; ns <= ns2; ns2 <= ns + 24] CffVmOf(n, o, l, pc, ns2)

fn fx_of_int{v:int}(v: int(v)):<> int =
    if v <= ~32768 then
        ~2147483647 - 1
    else if v >= 32767 then
        2147418112
    else
        v * WORD16_MODULUS

(* v / 65536 rounded half away from zero, exactly: the sum with the half step is taken in 64 bits. *)
fn fx_round(v: int):<> int = let
    val w = llint_of_any_int(v)
in
    if w >= 0LL then
        int_of_llint(llint_ndiv(llint_add(w, 32768LL), 65536LL))
    else
        int_of_llint(llint_sub(0LL, llint_ndiv(llint_add(llint_sub(0LL, w), 32768LL), 65536LL)))
end

(* A point beyond the 3000-point glyph limit is not recorded and a contour end beyond the
   512-entry table is not recorded: both counts stay at their capacity. *)
fn push_pt(f: !Font, x16: int, y16: int, fl: int):<1> void = let
    val n = font_get_point_count(f)
in
    if n < CFF_OUTLINE_MAX_POINTS then let
        val () = pt_set(f, n, fx_round(x16), fx_round(y16), fl)
    in
        font_set_point_count(f, n + 1)
    end else
        ()
end

(* A contour of at least two points is closed by recording its end; a shorter one is dropped
   by truncating the point table back to its start (a truncation never grows the table). *)
fn record_end(f: !Font, npts: PointCount, nends: ContourCount):<1> void =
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

(* The open contour (one that began at cur_start; none when it is negative) is closed; the state
   that follows always has no open contour. *)
fn close_contour(f: !Font, cur_start: CurStart):<1> void =
    if cur_start < 0 then
        ()
    else let
        val npts = font_get_point_count(f)
        val nends = font_get_contour_count(f)
    in
        if npts - cur_start > 1 then
            record_end(f, npts, nends)
        else
            truncate_points(f, npts, cur_start)
    end

fn vm_with_cursor{n,o,l,p,q,ns:nat | q <= l}(
    v: CffVmOf(n, o, l, p, ns),
    sp: CffSp,
    pc: int(q),
    x16: int,
    y16: int,
    cs: CurStart,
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
        x16 = x16,
        y16 = y16,
        cur_start = cs,
        done = v.done
    }

(* The next byte: an operator or operand read at pc is past once its own bytes are consumed. *)
fn vm_next{n,o,l,p,ns:nat | p < l}(
    v: CffVmOf(n, o, l, p, ns),
    sp: CffSp,
    x16: int,
    y16: int,
    cs: CurStart,
    hw: bool
):<> CffVmOf(n, o, l, p + 1, ns) =
    vm_with_cursor(v, sp, offset_in(v.len, v.pc, 1), x16, y16, cs, hw)

(* The frame is over: the cursor moves to the end of the window. *)
fn vm_end_frame{n,o,l,p,ns:nat | p <= l}(v: CffVmOf(n, o, l, p, ns)):<> CffVmOf(n, o, l, l, ns) =
    vm_with_cursor(v, v.sp, v.len, v.x16, v.y16, v.cur_start, v.have_width)

(* A value pushed onto a full operand stack is dropped (the stack keeps its 48 values). *)
fn push_value(f: !Font, sp: CffSp, fx: int):<1> CffSp =
    if sp < 48 then let
        val () = font_cff_stk_set(f, sp, fx)
    in
        sp + 1
    end else
        sp

fn vm_push_op{n,o,l,p,q,ns:nat | q <= l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    fx: int,
    npc: int(q)
):<1> CffVmOf(n, o, l, q, ns) = let
    val nsp = push_value(f, v.sp, fx)
in
    vm_with_cursor(v, nsp, npc, v.x16, v.y16, v.cur_start, v.have_width)
end

fn cff_moveto{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    dx16: int,
    dy16: int
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val () = close_contour(f, v.cur_start)
    val nx = saturating_sum(v.x16, dx16)
    val ny = saturating_sum(v.y16, dy16)
    val cs = font_get_point_count(f)
    val () = push_pt(f, nx, ny, 1)
in
    vm_next(v, 0, nx, ny, cs, true)
end

fn emit_cubic(
    f: !Font,
    x16: int,
    y16: int,
    dx1: int,
    dy1: int,
    dx2: int,
    dy2: int,
    dx3: int,
    dy3: int
):<1> @(int, int) = let
    val c1x = saturating_sum(x16, dx1)
    val c1y = saturating_sum(y16, dy1)
    val c2x = saturating_sum(c1x, dx2)
    val c2y = saturating_sum(c1y, dy2)
    val p3x = saturating_sum(c2x, dx3)
    val p3y = saturating_sum(c2y, dy3)
    val () = push_pt(f, c1x, c1y, 2)
    val () = push_pt(f, c2x, c2y, 3)
    val () = push_pt(f, p3x, p3y, 1)
in
    @(p3x, p3y)
end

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
    x16: int,
    y16: int
):<1> @(int, int) =
    if rem = 0 then
        @(x16, y16)
    else if sp - i < 2 then
        @(x16, y16)
    else let
        val nx = saturating_sum(x16, font_cff_stk_get(f, i))
        val ny = saturating_sum(y16, font_cff_stk_get(f, i + 1))
        val () = push_pt(f, nx, ny, 1)
    in
        run_rlineto(rem - 1, f, i + 2, sp, nx, ny)
    end

fun run_alt_lineto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    axis: CffAxis,
    x16: int,
    y16: int
):<1> @(int, int) =
    if rem = 0 then
        @(x16, y16)
    else if i >= sp then
        @(x16, y16)
    else let
        val d = font_cff_stk_get(f, i)
        val nx =
            case+ axis of
            | CffAlongX() => saturating_sum(x16, d)
            | CffAlongY() => x16
        val ny =
            case+ axis of
            | CffAlongX() => y16
            | CffAlongY() => saturating_sum(y16, d)
        val () = push_pt(f, nx, ny, 1)
    in
        run_alt_lineto(rem - 1, f, i + 1, sp, axis_other(axis), nx, ny)
    end

fun run_rrcurveto{n,i,lim:nat | lim <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    lim: int(lim),
    x16: int,
    y16: int
):<1> @(int, int) =
    if rem = 0 then
        @(x16, y16)
    else if lim - i < 6 then
        @(x16, y16)
    else let
        val @(nx, ny) = emit_cubic(
            f,
            x16,
            y16,
            font_cff_stk_get(f, i),
            font_cff_stk_get(f, i + 1),
            font_cff_stk_get(f, i + 2),
            font_cff_stk_get(f, i + 3),
            font_cff_stk_get(f, i + 4),
            font_cff_stk_get(f, i + 5)
        )
    in
        run_rrcurveto(rem - 1, f, i + 6, lim, nx, ny)
    end

fun run_vvcurveto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    dx1: int,
    x16: int,
    y16: int
):<1> @(int, int) =
    if rem = 0 then
        @(x16, y16)
    else if sp - i < 4 then
        @(x16, y16)
    else let
        val @(nx, ny) = emit_cubic(
            f,
            x16,
            y16,
            dx1,
            font_cff_stk_get(f, i),
            font_cff_stk_get(f, i + 1),
            font_cff_stk_get(f, i + 2),
            0,
            font_cff_stk_get(f, i + 3)
        )
    in
        run_vvcurveto(rem - 1, f, i + 4, sp, 0, nx, ny)
    end

fun run_hhcurveto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    dy1: int,
    x16: int,
    y16: int
):<1> @(int, int) =
    if rem = 0 then
        @(x16, y16)
    else if sp - i < 4 then
        @(x16, y16)
    else let
        val @(nx, ny) = emit_cubic(
            f,
            x16,
            y16,
            font_cff_stk_get(f, i),
            dy1,
            font_cff_stk_get(f, i + 1),
            font_cff_stk_get(f, i + 2),
            font_cff_stk_get(f, i + 3),
            0
        )
    in
        run_hhcurveto(rem - 1, f, i + 4, sp, 0, nx, ny)
    end

fn emit_alt_cubic(
    f: !Font,
    axis: CffAxis,
    x16: int,
    y16: int,
    a0: int,
    a1: int,
    a2: int,
    a3: int,
    extra: int
):<1> @(int, int) =
    case+ axis of
    | CffAlongY() => emit_cubic(f, x16, y16, 0, a0, a1, a2, a3, extra)
    | CffAlongX() => emit_cubic(f, x16, y16, a0, 0, a1, a2, extra, a3)

(* The optional fifth operand of an alternating curve is the last stack value. *)
fn alt_extra{i,sp:nat | i + 4 <= sp; sp <= 48}(f: !Font, i: int(i), sp: int(sp)):<1> int =
    if sp - i = 5 then
        font_cff_stk_get(f, i + 4)
    else
        0

fun run_alt_curveto{n,i,sp:nat | sp <= 48} .<n>. (
    rem: int(n),
    f: !Font,
    i: int(i),
    sp: int(sp),
    axis: CffAxis,
    x16: int,
    y16: int
):<1> @(int, int) =
    if rem = 0 then
        @(x16, y16)
    else if sp - i < 4 then
        @(x16, y16)
    else let
        val has_extra = (sp - i = 5)
        val extra = alt_extra(f, i, sp)
        val @(nx, ny) = emit_alt_cubic(
            f,
            axis,
            x16,
            y16,
            font_cff_stk_get(f, i),
            font_cff_stk_get(f, i + 1),
            font_cff_stk_get(f, i + 2),
            font_cff_stk_get(f, i + 3),
            extra
        )
    in
        if has_extra then
            run_alt_curveto(rem - 1, f, i + 5, sp, axis_other(axis), nx, ny)
        else
            run_alt_curveto(rem - 1, f, i + 4, sp, axis_other(axis), nx, ny)
    end

fn run_rcurveline_at{n,o,l,p,sp,ns:nat | p < l; 2 <= sp; sp <= 48}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    sp: int(sp)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val clim = sp - 2
    val @(cx, cy) = run_rrcurveto(sp, f, 0, clim, v.x16, v.y16)
    val @(nx, ny) = run_rlineto(1, f, clim, sp, cx, cy)
in
    vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
end

fn run_rcurveline{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val sp = v.sp
in
    if sp < 2 then
        vm_next(v, 0, v.x16, v.y16, v.cur_start, v.have_width)
    else
        run_rcurveline_at(f, v, sp)
end

fn run_rlinecurve_at{n,o,l,p,sp,ns:nat | p < l; 6 <= sp; sp <= 48}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    sp: int(sp)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val llim = sp - 6
    val @(lx, ly) = run_rlineto(sp, f, 0, llim, v.x16, v.y16)
    val @(nx, ny) = run_rrcurveto(1, f, llim, sp, lx, ly)
in
    vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
end

fn run_rlinecurve{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val sp = v.sp
in
    if sp < 6 then
        vm_next(v, 0, v.x16, v.y16, v.cur_start, v.have_width)
    else
        run_rlinecurve_at(f, v, sp)
end

fn run_flex_pair(
    f: !Font,
    x16: int,
    y16: int,
    dx1: int,
    dy1: int,
    dx2: int,
    dy2: int,
    dx3: int,
    dy3: int,
    dx4: int,
    dy4: int,
    dx5: int,
    dy5: int,
    dx6: int,
    dy6: int
):<1> @(int, int) = let
    val @(mx, my) = emit_cubic(f, x16, y16, dx1, dy1, dx2, dy2, dx3, dy3)
in
    emit_cubic(f, mx, my, dx4, dy4, dx5, dy5, dx6, dy6)
end

fn sk{k:nat | k < 64}(f: !Font, k: int(k)):<1> int = font_cff_stk_get(f, k)

fn sk64{k:nat | k < 64}(f: !Font, k: int(k)):<1> [r:int | I32_MIN <= r; r <= I32_MAX] llint(r) =
    llint_of_any_int(sk(f, k))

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

(* The two-byte flex operators: the operator byte and its escape byte both lie in the window. *)
fn run_flex1{n,o,l,p,ns:nat | p + 2 <= l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 2, ns) =
    if v.sp < 11 then
        vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), v.x16, v.y16, v.cur_start, v.have_width)
    else let
        val sdx = sum_five(f, 0, 2, 4, 6, 8)
        val sdy = sum_five(f, 1, 3, 5, 7, 9)
        val d6 = sk(f, 10)
        val horizontal = abs_llint(sdx) > abs_llint(sdy)
        val dx6 =
            if horizontal then
                d6
            else
                i32_clamped(llint_sub(0LL, sdx))
        val dy6 =
            if horizontal then
                i32_clamped(llint_sub(0LL, sdy))
            else
                d6
        val @(nx, ny) = run_flex_pair(
            f,
            v.x16,
            v.y16,
            sk(f, 0),
            sk(f, 1),
            sk(f, 2),
            sk(f, 3),
            sk(f, 4),
            sk(f, 5),
            sk(f, 6),
            sk(f, 7),
            sk(f, 8),
            sk(f, 9),
            dx6,
            dy6
        )
    in
        vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), nx, ny, v.cur_start, v.have_width)
    end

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
            x16 = v.x16,
            y16 = v.y16,
            cur_start = v.cur_start,
            done = true
        }
    else let
        val op2 = file_u8_at(f, v.image, offset_in(v.image, offset_in(v.image, v.off, v.pc), 1))
    in
        if op2 = 35 && v.sp >= 12 then let
            val @(nx, ny) = run_flex_pair(
                f,
                v.x16,
                v.y16,
                sk(f, 0),
                sk(f, 1),
                sk(f, 2),
                sk(f, 3),
                sk(f, 4),
                sk(f, 5),
                sk(f, 6),
                sk(f, 7),
                sk(f, 8),
                sk(f, 9),
                sk(f, 10),
                sk(f, 11)
            )
        in
            vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), nx, ny, v.cur_start, v.have_width)
        end else if op2 = 34 && v.sp >= 7 then let
            val @(nx, ny) = run_flex_pair(
                f,
                v.x16,
                v.y16,
                sk(f, 0),
                0,
                sk(f, 1),
                sk(f, 2),
                sk(f, 3),
                0,
                sk(f, 4),
                0,
                sk(f, 5),
                saturating_diff(0, sk(f, 2)),
                sk(f, 6),
                0
            )
        in
            vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), nx, ny, v.cur_start, v.have_width)
        end else if op2 = 36 && v.sp >= 9 then let
            val dy6 = i32_clamped(llint_sub(
                0LL,
                llint_add(sk64(f, 1), llint_add(sk64(f, 3), sk64(f, 7)))
            ))
            val @(nx, ny) = run_flex_pair(
                f,
                v.x16,
                v.y16,
                sk(f, 0),
                sk(f, 1),
                sk(f, 2),
                sk(f, 3),
                sk(f, 4),
                0,
                sk(f, 5),
                0,
                sk(f, 6),
                sk(f, 7),
                sk(f, 8),
                dy6
            )
        in
            vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), nx, ny, v.cur_start, v.have_width)
        end else if op2 = 37 then
            run_flex1(f, v)
        else
            vm_with_cursor(v, 0, offset_in(v.len, v.pc, 2), v.x16, v.y16, v.cur_start, v.have_width)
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
        x16 = v.x16,
        y16 = v.y16,
        cur_start = v.cur_start,
        done = false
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
    val dx1 = if start_i = 1 then font_cff_stk_get(f, 0) else 0
    val @(nx, ny) = run_vvcurveto(sp, f, start_i, sp, dx1, v.x16, v.y16)
in
    vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
end

fn vm_hhcurve{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    sp: CffSp
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val start_i = odd_start(sp)
    val dy1 = if start_i = 1 then font_cff_stk_get(f, 0) else 0
    val @(nx, ny) = run_hhcurveto(sp, f, start_i, sp, dy1, v.x16, v.y16)
in
    vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
end

fn vm_curve_or_line{n,o,l,p,b0,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns),
    b0: int(b0)
):<1> CffVmOf(n, o, l, p + 1, ns) = let
    val sp = v.sp
in
    if b0 = 5 then let
        val @(nx, ny) = run_rlineto(sp, f, 0, sp, v.x16, v.y16)
    in
        vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
    end else if b0 = 6 then let
        val @(nx, ny) = run_alt_lineto(sp, f, 0, sp, CffAlongX(), v.x16, v.y16)
    in
        vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
    end else if b0 = 7 then let
        val @(nx, ny) = run_alt_lineto(sp, f, 0, sp, CffAlongY(), v.x16, v.y16)
    in
        vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
    end else if b0 = 8 then let
        val @(nx, ny) = run_rrcurveto(sp, f, 0, sp, v.x16, v.y16)
    in
        vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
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
        val @(nx, ny) = run_alt_curveto(sp, f, 0, sp, axis, v.x16, v.y16)
    in
        vm_next(v, 0, nx, ny, v.cur_start, v.have_width)
    end else
        vm_next(v, 0, v.x16, v.y16, v.cur_start, v.have_width)
end

(* The first operand of a moveto is skipped when it is the leading width. *)
fn arg_base(have_width: bool, sp: CffSp, threshold: int):<1> [b:nat | b <= 1] int(b) =
    if not(have_width) andalso igt(sp, threshold) then
        1
    else
        0

fn vm_moveto_xy{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) =
    if v.sp < 2 then
        vm_next(v, 0, v.x16, v.y16, v.cur_start, true)
    else let
        val b = arg_base(v.have_width, v.sp, 2)
    in
        cff_moveto(f, v, font_cff_stk_get(f, b), font_cff_stk_get(f, b + 1))
    end

fn vm_moveto_x{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) =
    if v.sp < 1 then
        vm_next(v, 0, v.x16, v.y16, v.cur_start, true)
    else let
        val b = arg_base(v.have_width, v.sp, 1)
    in
        cff_moveto(f, v, font_cff_stk_get(f, b), 0)
    end

fn vm_moveto_y{n,o,l,p,ns:nat | p < l}(
    f: !Font,
    v: CffVmOf(n, o, l, p, ns)
):<1> CffVmOf(n, o, l, p + 1, ns) =
    if v.sp < 1 then
        vm_next(v, 0, v.x16, v.y16, v.cur_start, true)
    else let
        val b = arg_base(v.have_width, v.sp, 1)
    in
        cff_moveto(f, v, 0, font_cff_stk_get(f, b))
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
        val () = close_contour(f, v.cur_start)
    in
        @{
            image = v.image,
            off = v.off,
            len = v.len,
            pc = v.len,
            sp = 0,
            nstems = v.nstems,
            have_width = true,
            x16 = v.x16,
            y16 = v.y16,
            cur_start = ~1,
            done = true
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
        x16 = callee.x16,
        y16 = callee.y16,
        cur_start = callee.cur_start,
        done = callee.done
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
fn call_operand{s:int | 1 <= s; s <= 48}(f: !Font, sp: int(s)):<1> I32 =
    arith_div(font_cff_stk_get(f, sp - 1), WORD16_MODULUS)

(* The charstring runs as one loop over tail calls; subrs are the glyph's subroutine INDEXes, found
   once for the glyph. True when it ended (endchar or the end of the outermost window), false when
   the budget was spent. *)
fun cff_run{d,k,ns:nat | d <= 16; ns + 24 * k <= CFF_STEM_CAP} .<k,0>. (
    budget: int(k),
    depth: int(d),
    callers: CffCallers(d),
    f: !Font,
    subrs: SfntCffSubrs,
    v: CffVm(ns)
):<1> bool =
    if v.done then let
        val () = cff_free(callers)
    in
        true
    end else if budget = 0 then let
        val () = cff_free(callers)
    in
        false
    end else if v.pc >= v.len then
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
):<1> bool =
    case+ callers of
    | ~CffNoCaller() => let
            val () = close_contour(f, v.cur_start)
        in
            true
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
):<1> bool =
    cff_run(
        budget,
        depth,
        callers,
        f,
        subrs,
        vm_next(v, 0, v.x16, v.y16, v.cur_start, v.have_width)
    )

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
):<1> bool = let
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
):<1> bool = let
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
):<1> bool =
    if not(win.present) then
        cff_run(
            budget,
            depth,
            callers,
            f,
            subrs,
            vm_next(v, nsp, v.x16, v.y16, v.cur_start, v.have_width)
        )
    else let
        val callee = @{
            image = win.image,
            off = win.offset,
            len = win.length,
            pc = 0,
            sp = nsp,
            nstems = v.nstems,
            have_width = v.have_width,
            x16 = v.x16,
            y16 = v.y16,
            cur_start = v.cur_start,
            done = false
        }: CffVm(ns)
    in
        cff_run(budget, depth + 1, CffCaller(v, callers), f, subrs, callee)
    end

fn reject_cff_outline(f: !Font):<1> void = let
    val () = font_set_point_count(f, 0)
in
    font_set_contour_count(f, 0)
end

(* Points i .. i + n - 1, decoded in font units, taken to the size. *)
fun scale_points{n,i:nat | i + n <= POINT_LIMIT} .<n>. (
    n: int(n),
    f: !Font,
    i: int(i),
    scale: FtScale
):<1> void =
    if n = 0 then
        ()
    else let
        val () = pt_set(
            f,
            i,
            outline26_scaled(pt_x(f, i), scale),
            outline26_scaled(pt_y(f, i), scale),
            pt_on(f, i)
        )
    in
        scale_points(n - 1, f, i + 1, scale)
    end

fn cff_points{g:nat}(f: !Font, gid: int(g), scale: FtScale):<1> void = let
    val () = font_set_point_count(f, 0)
    val () = font_set_contour_count(f, 0)
    val win = font_cff_glyph_window(f, gid)
in
    if not(win.present) then
        ()
    else let
        val v0 = @{
            image = win.image,
            off = win.offset,
            len = win.length,
            pc = 0,
            sp = 0,
            nstems = 0,
            have_width = false,
            x16 = 0,
            y16 = 0,
            cur_start = ~1,
            done = false
        }: CffVm(0)
    in
        if cff_run(CFF_OPERATION_BUDGET, 0, CffNoCaller(), f, font_cff_glyph_subrs(f, gid), v0) then
            scale_points(font_get_point_count(f), f, 0, scale)
        else
            reject_cff_outline(f)
    end
end

implement load_cff_outline(f, gid, scale) = let
    val () = cff_points(f, gid, scale)
    val advance = g1int2int_int_llint((hmtx_metrics(f, gid)).advance)
in
    advance26_of(ft_mulfix{65535,FT_SCALE_MAX,402655232}(advance, scale))
end
