#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/saturating.hats"
staload "data_font/resources/font.sats"
staload "data_font/raster/font_fixed.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_cff_operators.sats"

(* Where the transient words start: behind the operand stack. *)
#define TRANSIENT_AT 48
#define TRANSIENT_WORDS 32

fun transient_clear{n:nat | n <= TRANSIENT_WORDS} .<n>. (n: int(n), f: !Font):<1> void =
    if n = 0 then
        ()
    else let
        val () = font_cff_stk_set(f, TRANSIENT_AT + n - 1, @{fx = 0})
    in
        transient_clear(n - 1, f)
    end

implement cff_transient_clear(f) = transient_clear(TRANSIENT_WORDS, f)

fn running(sp: CffSp):<> CffOperated = @{stage = CffRunning(), sp = sp}

fn operand_refused():<> CffOperated = @{stage = CffOperandRefused(), sp = 0}

datatype CffUnary =
      CffNot
    | CffAbs
    | CffNeg
    | CffSqrt

datatype CffBinary =
      CffAnd
    | CffOr
    | CffAdd
    | CffSub
    | CffDiv
    | CffEq
    | CffMul

(* The truths of the logical operators: 0 and 1. *)
fn cff_false():<> Cff16 = @{fx = 0}

fn cff_true():<> Cff16 = @{fx = 65536}

fn root(a: Cff16):<> Cff16 = let
    val v = llint_of_any_int(a.fx)
in
    if v > 0LL then
        @{fx = int_of_llint(ft_sqrt_fixed(v))}
    else
        @{fx = 0}
end

fn unary_value(kind: CffUnary, a: Cff16):<> Cff16 =
    case+ kind of
    | CffNot() => if a.fx = 0 then cff_true() else cff_false()
    | CffAbs() =>
        if a.fx < 0 then
            @{fx = saturating_diff(0, a.fx)}
        else
            a
    | CffNeg() => @{fx = saturating_diff(0, a.fx)}
    | CffSqrt() => root(a)

(* A product or a quotient past the 16.16 range is held at its end. *)
fn binary_value(kind: CffBinary, a: Cff16, b: Cff16):<> Cff16 =
    case+ kind of
    | CffAnd() =>
        if a.fx = 0 then
            cff_false()
        else if b.fx = 0 then
            cff_false()
        else
            cff_true()
    | CffOr() =>
        if a.fx <> 0 then
            cff_true()
        else if b.fx <> 0 then
            cff_true()
        else
            cff_false()
    | CffAdd() => @{fx = saturating_sum(a.fx, b.fx)}
    | CffSub() => @{fx = saturating_diff(a.fx, b.fx)}
    | CffEq() => if a.fx = b.fx then cff_true() else cff_false()
    | CffMul() => @{fx = i32_clamped(ft_mulfix{2147483648,2147483648,70368744177664}(
            llint_of_any_int(a.fx),
            llint_of_any_int(b.fx)
        ))}
    | CffDiv() => @{fx = i32_clamped(ft_divfix{2147483648,2147483648,140739635838976}(
            llint_of_any_int(a.fx),
            llint_of_any_int(b.fx)
        ))}

fn unary{s:nat | s <= 48}(f: !Font, kind: CffUnary, sp: int(s)):<1> CffOperated =
    if sp < 1 then
        operand_refused()
    else let
        val () = font_cff_stk_set(f, sp - 1, unary_value(kind, font_cff_stk_get(f, sp - 1)))
    in
        running(sp)
    end

fn binary{s:nat | s <= 48}(f: !Font, kind: CffBinary, sp: int(s)):<1> CffOperated =
    if sp < 2 then
        operand_refused()
    else let
        val a = font_cff_stk_get(f, sp - 2)
        val b = font_cff_stk_get(f, sp - 1)
        val () = font_cff_stk_set(f, sp - 2, binary_value(kind, a, b))
    in
        running(sp - 1)
    end

(* The first pair chooses the first value of the second one when it is in order. *)
fn if_else{s:nat | s <= 48}(f: !Font, sp: int(s)):<1> CffOperated =
    if sp < 4 then
        operand_refused()
    else if (font_cff_stk_get(f, sp - 2)).fx <= (font_cff_stk_get(f, sp - 1)).fx then
        running(sp - 3)
    else let
        val () = font_cff_stk_set(f, sp - 4, font_cff_stk_get(f, sp - 3))
    in
        running(sp - 3)
    end

fn duplicate{s:nat | s <= 48}(f: !Font, sp: int(s)):<1> CffOperated =
    if sp < 1 then
        operand_refused()
    else if sp >= 48 then
        operand_refused()
    else let
        val () = font_cff_stk_set(f, sp, font_cff_stk_get(f, sp - 1))
    in
        running(sp + 1)
    end

fn swap{i,j:nat | i < 48; j < 48}(f: !Font, i: int(i), j: int(j)):<1> void = let
    val a = font_cff_stk_get(f, i)
    val () = font_cff_stk_set(f, i, font_cff_stk_get(f, j))
in
    font_cff_stk_set(f, j, a)
end

fn exchange{s:nat | s <= 48}(f: !Font, sp: int(s)):<1> CffOperated =
    if sp < 2 then
        operand_refused()
    else let
        val () = swap(f, sp - 2, sp - 1)
    in
        running(sp)
    end

(* The operators that take a whole number k off the top of the stack; sp is what is left below it. *)
fn put{s:nat | s < 48}(f: !Font, k: [k:int] int(k), sp: int(s)):<1> CffOperated =
    if sp < 1 then
        operand_refused()
    else let
        val () =
            if k < 0 then
                ()
            else if k >= TRANSIENT_WORDS then
                ()
            else
                font_cff_stk_set(f, TRANSIENT_AT + k, font_cff_stk_get(f, sp - 1))
    in
        running(sp - 1)
    end

fn get{s:nat | s < 48}(f: !Font, k: [k:int] int(k), sp: int(s)):<1> CffOperated =
    if k < 0 then
        running(sp)
    else if k >= TRANSIENT_WORDS then
        running(sp)
    else let
        val () = font_cff_stk_set(f, sp, font_cff_stk_get(f, TRANSIENT_AT + k))
    in
        running(sp + 1)
    end

(* A copy of the value k below the top; the top itself for a negative k, the bottom for one past it. *)
fn index_copy{s:nat | s < 48}(f: !Font, k: [k:int] int(k), sp: int(s)):<1> CffOperated =
    if sp < 1 then
        running(sp)
    else let
        val v =
            if k < 0 then
                font_cff_stk_get(f, sp - 1)
            else if k >= sp then
                font_cff_stk_get(f, 0)
            else
                font_cff_stk_get(f, sp - 1 - k)
        val () = font_cff_stk_set(f, sp, v)
    in
        running(sp + 1)
    end

fun reversed{i,j:nat | i <= j; j <= 48} .<j-i>. (f: !Font, i: int(i), j: int(j)):<1> void =
    if j - i < 2 then
        ()
    else let
        val () = swap(f, i, j - 1)
    in
        reversed(f, i + 1, j - 1)
    end

(* The first n values of the stack turned by k places toward the top, as cf2_stack_roll does: from the
   bottom, where the specification counts them from the top. *)
fn turned{n:nat | 2 <= n; n <= 48}{k:nat | k < n}(f: !Font, n: int(n), k: int(k)):<1> void = let
    val () = reversed(f, 0, n)
    val () = reversed(f, 0, k)
in
    reversed(f, k, n)
end

fn turn_places{n:pos}{k:int | ~32768 <= k; k <= 32768}(
    n: int(n),
    k: int(k)
):<> [r:nat | r < n] int(r) =
    if k >= 0 then
        k % n
    else let
        val back = (0 - k) % n
    in
        if back > 0 then n - back else 0
    end

(* A value taken as an index or a count: the whole number it is, if it is one. *)
typedef CffWhole = [k:int | ~32768 <= k; k <= 32767] int(k)

fn whole_part(v: Cff16):<> CffWhole = ft_floor_div(v.fx, 65536)

fn is_whole(v: Cff16):<> bool = 65536 * whole_part(v) = v.fx

(* n values turned by k places over the sp left on the stack; fewer than two stay as they are. *)
fn roll{s:nat | s <= 48}(f: !Font, n: CffWhole, k: CffWhole, sp: int(s)):<1> CffOperated =
    if n < 2 then
        running(sp)
    else if n > sp then
        operand_refused()
    else let
        val () = turned(f, n, turn_places(n, k))
    in
        running(sp)
    end

(* The operators whose last operand is an index or a shift. *)
datatype CffPicking =
      CffPut
    | CffGet
    | CffIndex
    | CffRoll

fn picking{s:nat | s <= 48}(f: !Font, kind: CffPicking, sp: int(s)):<1> CffOperated =
    if sp < 1 then
        operand_refused()
    else let
        val top = font_cff_stk_get(f, sp - 1)
        val k = whole_part(top)
    in
        if not(is_whole(top)) then
            operand_refused()
        else
            case+ kind of
            | CffPut() => put(f, k, sp - 1)
            | CffGet() => get(f, k, sp - 1)
            | CffIndex() => index_copy(f, k, sp - 1)
            | CffRoll() =>
                if sp < 2 then
                    operand_refused()
                else let
                    val count = font_cff_stk_get(f, sp - 2)
                in
                    if is_whole(count) then
                        roll(f, whole_part(count), k, sp - 2)
                    else
                        operand_refused()
                end
    end

implement cff_operate(f, operator, sp) =
    if operator = 3 then
        binary(f, CffAnd(), sp)
    else if operator = 4 then
        binary(f, CffOr(), sp)
    else if operator = 5 then
        unary(f, CffNot(), sp)
    else if operator = 9 then
        unary(f, CffAbs(), sp)
    else if operator = 10 then
        binary(f, CffAdd(), sp)
    else if operator = 11 then
        binary(f, CffSub(), sp)
    else if operator = 12 then
        binary(f, CffDiv(), sp)
    else if operator = 14 then
        unary(f, CffNeg(), sp)
    else if operator = 15 then
        binary(f, CffEq(), sp)
    else if operator = 18 then (
        if sp < 1 then
            operand_refused()
        else
            running(sp - 1)
    ) else if operator = 20 then
        picking(f, CffPut(), sp)
    else if operator = 21 then
        picking(f, CffGet(), sp)
    else if operator = 22 then
        if_else(f, sp)
    else if operator = 23 then
        @{stage = CffOperatorRefused(), sp = 0}
    else if operator = 24 then
        binary(f, CffMul(), sp)
    else if operator = 26 then
        unary(f, CffSqrt(), sp)
    else if operator = 27 then
        duplicate(f, sp)
    else if operator = 28 then
        exchange(f, sp)
    else if operator = 29 then
        picking(f, CffIndex(), sp)
    else if operator = 30 then
        picking(f, CffRoll(), sp)
    else
        running(0)
