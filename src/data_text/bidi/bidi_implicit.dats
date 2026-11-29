#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_predicates.sats"
staload "data_text/bidi/bidi_resolution.sats"

(* I1 and I2: the level rises for L, R, EN and AN only; the remaining
   classes do not exist after the weak and neutral rules, and the rules give
   them no increment. *)
fun increment(kind: BidiClass, level: int): int =
    case+ kind of
    | BL() => imod(level, 2)
    | BR() => isub(1, imod(level, 2))
    | BEN() => isub(2, imod(level, 2))
    | BAN() => isub(2, imod(level, 2))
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

fun resolve{s:nat}{w:nat}{m,i:nat | i + m <= s} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w),
    i: int(i)
): void =
    if m = 0 then
        ()
    else let
        val cp = bidi_sequence_index(seq, i)
        val level = bidi_level_at(work, cp)
        val next = iadd(level, increment(bidi_current_at(work, cp), level))
        val () = bidi_set_level_at(work, cp, next)
    in
        resolve(m - 1, work, seq, i + 1)
    end

implement bidi_implicit_levels(work, seq) = resolve(bidi_sequence_count(seq), work, seq, 0)
