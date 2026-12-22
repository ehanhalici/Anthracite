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
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_status.sats"
staload "data_text/bidi/bidi_runs.sats"
staload "data_text/bidi/bidi_weak.sats"
staload "data_text/bidi/bidi_bracket_pairs.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

fn resolve_sequence{s:nat}{w:nat}(
    work: !BidiWorkOf(w),
    text: !ScalarText,
    brackets: !BidiBrackets,
    seq: !BidiSequenceOf(s, w)
):<1> bool = let
    val () = bidi_weak_marks(work, seq)
    val () = bidi_weak_numbers(work, seq)
    val () = bidi_weak_latin(work, seq)
in
    if bidi_resolve_brackets(brackets, text, work, seq) then let
        val () = bidi_resolve_neutrals(work, seq)
        val () = bidi_implicit_levels(work, seq)
    in
        true
    end else
        false
end

fn resolve_root{w:nat | w <= SZ_MAX}{i:nat | i < w}(
    work: !BidiWorkOf(w),
    text: !ScalarText,
    brackets: !BidiBrackets,
    runs: !BidiRunsOf(w),
    i: int(i)
):<1> bool =
    if bidi_run_incoming(runs, i) then
        true
    else
        case+ bidi_runs_sequence(runs, i) of
        | ~SequenceBroken() => false
        | ~SequenceBuilt(seq) => let
                val ok = resolve_sequence(work, text, brackets, seq)
                val () = bidi_sequence_dispose(seq)
            in
                ok
            end

fun roots{w:nat | w <= SZ_MAX}{m,i:nat | i + m <= w} .<m>. (
    m: int(m),
    work: !BidiWorkOf(w),
    text: !ScalarText,
    brackets: !BidiBrackets,
    runs: !BidiRunsOf(w),
    i: int(i)
):<1> bool =
    if m = 0 then
        true
    else if resolve_root(work, text, brackets, runs, i) then
        roots(m - 1, work, text, brackets, runs, i + 1)
    else
        false

(* The links are valid: every run is a root candidate. *)
fn resolve_linked{w:nat | w <= SZ_MAX}(
    work: !BidiExplicitOf(w) >> BidiWorkOf(w),
    text: !ScalarText,
    brackets: !BidiBrackets,
    runs: !BidiRunsOf(w),
    counts: RunCountsOf(w),
    base: BidiBase
):<1> bool = let
    val linked = bidi_runs_link(runs, work, counts, base)
    prval () = bidi_levels_widen(work)
in
    if linked then
        roots(counts.runs, work, text, brackets, runs, 0)
    else
        false
end

fn resolve_runs{w:nat | w <= SZ_MAX}(
    work: !BidiExplicitOf(w) >> BidiWorkOf(w),
    text: !ScalarText,
    brackets: !BidiBrackets,
    base: BidiBase
):<1> bool = let
    val runs = bidi_runs_make(bidi_count(work))
    val counts = bidi_runs_build(runs, work)
    val ok = resolve_linked(work, text, brackets, runs, counts, base)
    val () = bidi_runs_dispose(runs)
in
    ok
end

implement bidi_resolve(work, text, brackets, direction) = let
    val n = bidi_count(work)
    val () = bidi_match_isolates(work)
    val base = bidi_paragraph_level(work, direction)
    val () = bidi_explicit_levels(work, base)
    val links = (
        if resolve_runs(work, text, brackets, base) then
            LinksSound()
        else
            LinksBroken()
    ): BidiLinks
in
    @{links = links, base = base}
end

implement bidi_links_sound(links) =
    case+ links of
    | LinksSound() => true
    | LinksBroken() => false
