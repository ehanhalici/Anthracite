#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_resolution.sats"

(* I1 and I2: the level rises for L, R, EN and AN only; the remaining
   classes do not exist after the weak and neutral rules, and the rules give
   them no increment. *)
fn increment(kind: BidiClass, level: BidiDepth):<> [k:nat | k <= 2] int(k) =
    case+ kind of
    | BL() => level % 2
    | BR() => 1 - level % 2
    | BEN() => 2 - level % 2
    | BAN() => 2 - level % 2
    | BAL() => 0
    | BES() => 0
    | BET() => 0
    | BCS() => 0
    | BB() => 0
    | BS() => 0
    | BWS() => 0
    | BON() => 0
    | BLRE() => 0
    | BLRO() => 0
    | BRLE() => 0
    | BRLO() => 0
    | BPDF() => 0
    | BNSM() => 0
    | BBN() => 0
    | BFSI() => 0
    | BLRI() => 0
    | BRLI() => 0
    | BPDI() => 0

(* All scalars of an isolating run sequence have its level (X10), so the raised level is that one's:
   at most 127. *)
fun resolve{s:nat | s <= SZ_MAX}{w:nat}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    level: BidiDepth,
    i: int(i)
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val cp = bidi_sequence_index(seq, i)
        val () = bidi_set_level_at(work, cp, level + increment(bidi_current_at(work, cp), level))
    in
        resolve(m - 1, work, seq, level, i + 1)
    end

implement bidi_implicit_levels(work, seq) = let
    val n = bidi_sequence_count(seq)
in
    resolve(n, work, seq, bidi_sequence_level(seq), 0)
end
