(* The numbers of card_node.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "win_wl/wl_surface.sats"
staload "surf_gl_wl/card_node.sats"
#include "foundation/quotient.hats"

(* ---- The numbers of a device ---- *)

(* The k lowest bits of wide as a number below n: place is what the highest of them is worth, and at is the
   number the ones above made. *)
fun low_number{n:pos | n <= 1048576}{place,at:nat | at < n; at + 2 * place <= n}{k:nat} .<k>. (
    wide: Wide,
    k: int(k),
    place: int(place),
    at: int(at)
):<> natLt(n) =
    if k = 0 then
        at
    else let
        prval () = quotient_mul_le{place}{2}()
        val half = arith_ndiv(place, 2)
    in
        if g0uint_land(g0uint_lsr(wide, k - 1), 1ULL) = 0ULL then
            low_number{n}(wide, k - 1, half, at)
        else if place > 0 then
            low_number{n}(wide, k - 1, half, at + place)
        else
            at
    end

implement device_major(device) = low_number{4096}(g0uint_lsr(device, 8), 12, 2048, 0)

implement device_minor(device) = let
    val low = g0uint_land(device, 0xFFULL)
    val high = g0uint_land(g0uint_lsr(device, 12), 0xFFF00ULL)
in
    low_number{1048576}(g0uint_lor(high, low), 20, 524288, 0)
end

(* ---- Paths ---- *)

(* The digits a device number has at most. *)
#define DIGITS_MAX 7

(* What the digit number k from the right is worth. *)
fn digit_place{k:pos | k <= DIGITS_MAX}(k: int(k)):<> [p:pos | p <= 1000000] int(p) =
    if k = 1 then
        1
    else if k = 2 then
        10
    else if k = 3 then
        100
    else if k = 4 then
        1000
    else if k = 5 then
        10000
    else if k = 6 then
        100000
    else
        1000000

(* How many digits v has. *)
fun digits_in{v:nat}{k:pos | k <= DIGITS_MAX} .<DIGITS_MAX-k>. (
    v: int(v),
    k: int(k)
):<> [m:pos | m <= DIGITS_MAX] int(m) =
    if k = DIGITS_MAX then
        k
    else if v < digit_place(k + 1) then
        k
    else
        digits_in(v, k + 1)

(* The k last digits of v. *)
fun push_digits{v:nat}{k:nat | k <= DIGITS_MAX} .<k>. (
    path: &Buf >> _,
    v: int(v),
    k: int(k)
):<1> void =
    if k = 0 then
        ()
    else let
        val upto = quotient(v, digit_place(k))
        val () = buf_push(path, 48 + upto % 10)
    in
        push_digits(path, v, k - 1)
    end

fn push_number{v:nat}(path: &Buf >> _, v: int(v)):<1> void = push_digits(path, v, digits_in(v, 1))

(* Room for the longest of the paths. *)
#define PATH_BYTES 64

implement node_of_card(device, k) = let
    var path = buf_make(PATH_BYTES)
    val () = buf_push_cstr(path, "/sys/dev/char/")
    val () = push_number(path, device_major(device))
    val () = buf_push_cstr(path, ":")
    val () = push_number(path, device_minor(device))
    val () = buf_push_cstr(path, "/device/drm/renderD")
    val () = push_number(path, k)
    val () = buf_terminate(path)
in
    path
end

implement node_path(k) = let
    var path = buf_make(PATH_BYTES)
    val () = buf_push_cstr(path, "/dev/dri/renderD")
    val () = push_number(path, k)
    val () = buf_terminate(path)
in
    path
end

(* ---- How pixels lie ---- *)

implement modifier_usable(modifier, planes) =
    if modifier = MODIFIER_UNSAID then
        false
    else
        planes = 1
