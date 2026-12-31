(* The program's pixels on a finer screen (foundation/screen_fit.sats): where the two are the same no number changes, and
   on a finer one the pieces of a side cover it. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
#include "foundation/checked_ix.hats"

(* One failed check, named. *)
fn check(what: string, ok: bool): [x:nat | x <= 1] int(x) = let
    val () =
        if ok then
            ()
        else
            println!("event=check status=failed what=", what)
in
    test_miss(ok)
end

(* A side of n pixels of the screen, from the first to the last. *)
fun sides_covered{n:pos | n <= 4000} .<n>. (n: int(n), d: Density): bool = let
    val own = fitted_side(n, d)
    val covers = edge_after(own, d) >= n
    val last_is_needed = own = 1 orelse edge_before(own - 1, d) < n
    val ok = covers andalso last_is_needed
in
    if n = 1 then
        ok
    else
        ok andalso sides_covered(n - 1, d)
end

fun unchanged{n:nat | n <= 4000} .<n>. (n: int(n)): bool = let
    val same = edge_before(n, DENSITY_ONE) = n andalso edge_after(n, DENSITY_ONE) = n
in
    if n = 0 then
        same
    else
        same andalso fitted_side(n, DENSITY_ONE) = n andalso unchanged(n - 1)
end

implement main0() = let
    val whole = screen_as_is(1100, 720)
    val errors =
        check("the same pixels", unchanged(4000))
            + check("a phone is covered", sides_covered(4000, 168))
            + check("a screen between is covered", sides_covered(4000, 85))
            + check("the finest is covered", sides_covered(4000, 512))
            + check("a coarser one is none", density_nearest(10) = 64)
            + check("none is finer than the finest", density_nearest(100000) = 512)
            + check("a density between stays", density_nearest(168) = 168)
            + check("a pixel is a pixel", density_ratio(whole.density) = 1.0)
            + check("two and five eighths", density_ratio(168) = 2.625)
            + check("the largest side", fitted_side(PX_MAX_VALUE, 512) = 2097152)
            + check("the largest edge", edge_after(PX_SUM_MAX_VALUE, 512) = 1073741824)
    val () = println!("event=screen_fit_contracts errors=", errors)
in
    if errors > 0 then exit(1) else ()
end
