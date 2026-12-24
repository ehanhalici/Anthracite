(* The modifiers of an X11 state word (win_x11/x11_decode.sats), over all 2^13 words the server can
   report: control, shift and alt are the bits of 4, 1 and 8 taken by division, and no other bit (the
   locks, the other modifiers, the held buttons) changes them. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "win/input.sats"
staload "win_x11/x11_decode.sats"

#define STATE_WORDS 8192

fn has_bit{n:nat}{p:pos}(n: int(n), place: int(p)): bool = (n / place) mod 2 = 1

fn same(a: bool, b: bool): bool = if a then b else ~b

fun wrong_from{n:nat | n <= STATE_WORDS} .<STATE_WORDS-n>. (n: int(n), wrong: Nat): Nat =
    if n < STATE_WORDS then let
        val mods = x11_mods_of(g0int2uint_int_uint(n))
        val ok =
            same(mods.ctrl, has_bit(n, 4))
                andalso same(mods.shift, has_bit(n, 1))
                andalso same(mods.alt, has_bit(n, 8))
    in
        wrong_from(n + 1, wrong + test_miss(ok))
    end else
        wrong

implement main() = let
    val errors = wrong_from(0, 0)
    val () = println!("event=x11_decode_contract words=", STATE_WORDS, " errors=", errors)
in
    if errors = 0 then 0 else 1
end
