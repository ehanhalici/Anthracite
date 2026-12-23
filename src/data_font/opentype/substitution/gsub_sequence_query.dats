#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/opentype/substitution/gsub_sequence_work.sats"

implement gsub_sequence_refused{m}(found) =
    @{found = found, span = @{offset = 0, length = 0}, count = 0}

fn view_at{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> GsubSequenceViewOf(n) =
    if s.length < 2 then
        gsub_sequence_refused{n}(SequenceOutside())
    else let
        val count = ot_u16_at(b, s, 0)
    in
        if 2 + 2 * count > s.length then
            gsub_sequence_refused{n}(SequenceOutside())
        else
            @{found = SequenceMatched(), span = s, count = count}
    end

(* The slot of the glyph is a set: the coverage total is the set count. *)
implement gsub_sequences_query_info_in{n,m}(b, info, glyph) = let
    val slot = ot_coverage_slot_bound{n,m}(b, info.coverage, glyph)
in
    if not(slot.found) then
        gsub_sequence_refused{n}(SequenceMissed())
    else let
        val child = gsub_sequence_child_in(b, info, slot.at)
        val s = ot_span_lift(child.span)
    in
        if ot_span_in(bufn_len(b), s) then
            view_at(b, s)
        else
            gsub_sequence_refused{n}(SequenceOutside())
    end
end

implement gsub_sequence_glyph_n(b, view, index) = ot_u16_at(b, view.span, 2 + 2 * index)

(* The 1-based choice is below or at the count of the opened view; its glyph is choice-1. *)
fun picked{nb,n,c:nat}(
    b: !BufN(nb),
    view: GsubSequenceViewIn(nb, n),
    glyph: natLte(65535),
    choice: int(c)
):<1> GsubAlternateResult =
    case+ view.found of
    | SequenceMissed() => @{found = SequenceMissed(), glyph = glyph}
    | SequenceOutside() => @{found = SequenceOutside(), glyph = glyph}
    | SequenceMatched() =>
        if choice < 1 then
            @{found = SequenceMissed(), glyph = glyph}
        else if choice > view.count then
            @{found = SequenceMissed(), glyph = glyph}
        else let
            val picked = gsub_sequence_glyph_n(b, view, choice - 1)
        in
            @{found = SequenceMatched(), glyph = picked}
        end

implement gsub_alternate_select_info_in{n,m}(b, info, glyph, choice) =
    picked(b, gsub_sequences_query_info_in{n,m}(b, info, glyph), glyph, choice)
