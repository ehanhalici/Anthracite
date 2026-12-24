#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"
staload "os/process.sats"
staload "foundation/pixel.sats"

(* The proven 64-bit operations of foundation/doc_pixel_ops.hats at the edges of the document
   coordinate class DocPx (DOC_PX_MAX = 2^60, docpx_rows at most 2^57) and of the signed 64-bit range. Every operand is
   built from k = argc = 1, a run-time value, so nothing is folded at compile time; the build adds
   -fsanitize=undefined, so an operation that overflowed in C would stop the test. *)

typedef Errors(n:int) = [e:nat | e <= n] int(e)

fun expect(name: string, got: llint, want: llint): Errors(1) =
    if got = want then
        0
    else let
        val () = println!(
            "event=doc_pixel_contract status=failed case=",
            name,
            " got=",
            got,
            " want=",
            want
        )
    in
        1
    end

(* 2^30 rows of 2^27 pixels: the largest document height, 2^57. *)
fun heights{k:int | k == 1}(k: int(k)): Errors(4) = let
    val rows = 1073741823 + k
    val lh = 134217727 + k
    val top = docpx_rows(rows, lh)
in
    expect("max_rows_times_max_line", top, 144115188075855872LL)
        + expect("sum_past_int32", docpx_rows(65535 + k, 32768 + k), 2147549184LL)
        + expect("sixty_three_maxima", top * llint_of_int(63), 9079256848778919936LL)
        + expect("difference", top - (top + llint_of_int(k)), ~1LL)
end

(* The two words a 64-bit coordinate is kept in: the quotient and remainder by 2^30. *)
fun words{k:int | k == 1}(k: int(k)): Errors(2) = let
    val top = llint_of_int(1073741823 + k) * llint_of_int(134217728)
    val unit = llint_of_int(1073741823 + k)
in
    expect("high_word", top / unit, 134217728LL)
        + expect("low_word", (top + llint_of_int(1073741822 + k)) % unit, 1073741823LL)
end

(* The stored words of the largest document coordinate, 2^60, and of the one below it: the high
   word is 2^30 only with a low word of 0; joining the words gives the coordinate back. *)
fun splits{k:int | k == 1}(k: int(k)): Errors(6) = let
    val top = llint_of_int(1073741823 + k) * llint_of_int(1073741824)
    val below = top - llint_of_int(k)
    val @(th, tl) = docpx_split(top)
    val @(bh, bl) = docpx_split(below)
in
    expect("max_high_word", llint_of_int(th), 1073741824LL)
        + expect("max_low_word", llint_of_int(tl), 0LL)
        + expect("max_joined", docpx_join(th, tl), 1152921504606846976LL)
        + expect("below_high_word", llint_of_int(bh), 1073741823LL)
        + expect("below_low_word", llint_of_int(bl), 1073741823LL)
        + expect("below_joined", docpx_join(bh, bl), 1152921504606846975LL)
end

(* The narrowing back to an int at both int32 ends. *)
fun narrowings{k:int | k == 1}(k: int(k)): Errors(2) = let
    val top = llint_of_int(2147483646 + k)
    val bottom = llint_of_int(~2147483647 - k)
in
    expect("narrow_max", llint_of_int(int_of_llint(top)), 2147483647LL)
        + expect("narrow_min", llint_of_int(int_of_llint(bottom)), ~2147483648LL)
end

(* The widening of an unindexed int at both int32 ends. *)
fun widenings{k:int | k == 1}(k: int(k)): Errors(2) = let
    val top: int = 2147483646 + k
    val bottom: int = ~2147483647 - k
in
    expect("widen_max", llint_of_any_int(top), 2147483647LL)
        + expect("widen_min", llint_of_any_int(bottom), ~2147483648LL)
end

(* A window distance is exact up to 2^30 either way and cut there past it. *)
fun distances{k:int | k == 1}(k: int(k)): Errors(8) = let
    val far = llint_of_int(1073741823 + k)
    val top = docpx_rows(1073741823 + k, 134217727 + k)
in
    expect("offset_below", llint_of_int(docpx_offset(far, 0LL)), 1073741824LL)
        + expect("offset_below_cut", llint_of_int(docpx_offset(far + 1LL, 0LL)), 1073741824LL)
        + expect("offset_above", llint_of_int(docpx_offset(0LL, far)), ~1073741824LL)
        + expect("offset_above_cut", llint_of_int(docpx_offset(0LL, far + 1LL)), ~1073741824LL)
        + expect("height_longest", llint_of_int(docpx_height(far)), 1073741824LL)
        + expect("height_cut", llint_of_int(docpx_height(top)), 1073741824LL)
        + expect("offset_deep", llint_of_int(docpx_offset(top, top - far + 7LL)), 1073741817LL)
        + expect("offset_highest", llint_of_int(docpx_offset(0LL, top)), ~1073741824LL)
end

(* A document y is placed in the window under its top, exact up to 2^30 either way and cut there
   past it, also where the top itself is as far off as a place can be. *)
fun places{k:int | k == 1}(k: int(k)): Errors(7) = let
    val edge = 1073741823 + k
    val top = docpx_rows(edge, 134217727 + k)
in
    expect("window_top", llint_of_int(docpx_window(72, 0LL, 0LL)), 72LL)
        + expect("window_scrolled", llint_of_int(docpx_window(72, 500LL, 700LL)), ~128LL)
        + expect("window_deep", llint_of_int(docpx_window(72, top, top - 5LL)), 77LL)
        + expect("window_below", llint_of_int(docpx_window(edge - 1, 1LL, 0LL)), 1073741824LL)
        + expect("window_below_cut", llint_of_int(docpx_window(edge, 1LL, 0LL)), 1073741824LL)
        + expect("window_above_cut", llint_of_int(docpx_window(~edge, 0LL, 1LL)), ~1073741824LL)
        + expect("window_far_top", llint_of_int(docpx_window(~edge, top, 0LL)), 1073741824LL)
end

(* whole * part / unit is exact where the product itself passes 64 bits, and stays within whole. *)
fun scalings{k:int | k == 1}(k: int(k)): Errors(6) = let
    val one = llint_of_int(k)
    val top = one * 1152921504606846976LL
    val both = top + top
    val half = one * 1073741824LL
    val part = half + half
in
    expect("scaled_small", docpx_scaled(one * 700LL, one * 37LL, one * 1000LL), 25LL)
        + expect("scaled_none", docpx_scaled(both, one - 1LL, part), 0LL)
        + expect("scaled_whole", docpx_scaled(both, part, part), 2305843009213693952LL)
        + expect("scaled_half", docpx_scaled(both, half, part), 1152921504606846976LL)
        + expect("scaled_rest", docpx_scaled(both - one, part - one, part), 2305843008139952127LL)
        + expect("scaled_long_unit", docpx_scaled(part, part, both), 2LL)
end

implement main0() = let
    val k = airlock_int(argument_count())
in
    if k = 1 then let
        val sizes = heights(k) + words(k) + splits(k) + scalings(k)
        val errors = sizes + narrowings(k) + widenings(k) + distances(k) + places(k)
    in
        println!("event=doc_pixel_contracts errors=", errors)
    end else
        println!("event=doc_pixel_contracts status=failed reason=argc value=", k)
end
