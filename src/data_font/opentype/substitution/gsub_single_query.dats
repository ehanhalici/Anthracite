#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "data_font/opentype/substitution/gsub_single_work.sats"

(* The glyph is a glyph ID (0..65535) by its type, so the delta sum is a proven int. *)
fn delta_out{m:nat}{g:nat | g <= 65535}(
    info: GsubSingleInfoOf(m),
    glyph: int(g)
):<> GsubSingleResult = let
    val sum = gsub_delta_add(glyph, info.delta)
in
    @{matched = true, glyph = sum}
end

(* One coverage search per query: a delta needs only whether the glyph is covered, an array its slot.
   The glyph array lies inside the table's span after the head (validated at the parse and typed in the
   bound subtable), and a covered slot is below the coverage total, which the parse made the array
   count: the replacement glyph is a proven read. *)
fn query_at{n,m:nat | m <= n}{g:nat | g <= 65535}(
    b: !BufN(n),
    info: GsubSingleInfoOf(m),
    glyph: int(g)
):<1> GsubSingleResult =
    case+ info.encoding of
    | GsubDelta() => let
            val found = ot_coverage_index_bound_at{n,m}(b, info.coverage, glyph)
        in
            if found.found then
                delta_out{m}{g}(info, glyph)
            else
                @{matched = false, glyph = glyph}
        end
    | GsubArray() => let
            val slot = ot_coverage_slot_bound_at{n,m}(b, info.coverage, glyph)
        in
            if slot.found then let
                val out = ot_u16_at(b, info.span, info.head + 2 * slot.at)
            in
                @{matched = true, glyph = out}
            end else
                @{matched = false, glyph = glyph}
        end

implement gsub_single_query_bound{n,m}(b, info, glyph) = query_at{n,m}(b, info, glyph)
