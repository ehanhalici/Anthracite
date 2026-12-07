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

fun output_unbound(glyph: natLte(65535)): natLte(65535) = let
    val () = println!("event=gsub_single status=rejected reason=glyph_outside_table")
in
    glyph
end

(* The glyph array lies inside the table's span after the head (validated at the parse and typed in the
   bound subtable); a slot outside the array is logged and leaves the glyph unchanged. The coverage
   total and the array count are equal by the parse, which the type does not state. *)
fun array_out{n,m:nat | m <= n}{i:nat}(
    b: !BufN(n),
    info: GsubSingleInfoOf(m),
    glyph: natLte(65535),
    index: int(i)
): natLte(65535) =
    if index >= info.count then
        output_unbound(glyph)
    else
        ot_u16n(b, info.span, info.head + 2 * index)

(* The glyph is a glyph ID (0..65535) by its type, so the delta sum is a proven int. *)
fun delta_out{m:nat}{g:nat | g <= 65535}(
    info: GsubSingleInfoOf(m),
    glyph: int(g)
): GsubSingleResult = let
    val sum = gsub_delta_add(glyph, info.delta)
in
    @{matched = true, glyph = sum}
end

fun query_at{n,m:nat | m <= n}{g:nat | g <= 65535}(
    b: !BufN(n),
    info: GsubSingleInfoOf(m),
    glyph: int(g)
): GsubSingleResult = let
    val found = ot_coverage_index_bound_at{n,m}(b, info.coverage, glyph)
in
    if found.found then (
        case+ info.encoding of
        | GsubDelta() => delta_out{m}{g}(info, glyph)
        | GsubArray() => let
                val out = array_out{n,m}(b, info, glyph, found.index)
            in
                @{matched = true, glyph = out}
            end
    ) else
        @{matched = false, glyph = glyph}
end

implement gsub_single_query_bound{n,m}(b, info, glyph) = query_at{n,m}(b, info, glyph)
