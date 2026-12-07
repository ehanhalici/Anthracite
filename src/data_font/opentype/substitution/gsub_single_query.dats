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

fun output_unbound(glyph: int): int = let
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
    glyph: int,
    index: int(i)
): int =
    if index >= info.count then
        output_unbound(glyph)
    else
        ot_u16n(b, info.span, info.head + 2 * index)

(* A glyph ID is 0..65535; a covered one always is, and one that is not is no match. *)
fun delta_out{m:nat}{g:int}(info: GsubSingleInfoOf(m), glyph: int(g)): GsubSingleResult =
    if glyph < 0 then
        @{matched = false, glyph = glyph}
    else if glyph > 65535 then
        @{matched = false, glyph = glyph}
    else
        @{matched = true, glyph = gsub_delta_add(glyph, info.delta)}

fun query_at{n,m:nat | m <= n}{g:int}(
    b: !BufN(n),
    info: GsubSingleInfoOf(m),
    glyph: int(g)
): GsubSingleResult = let
    val found = ot_coverage_index_bound_at{n,m}(b, info.coverage, glyph)
in
    if found.found then (
        case+ info.encoding of
        | GsubDelta() => delta_out{m}{g}(info, glyph)
        | GsubArray() => @{matched = true, glyph = array_out{n,m}(b, info, glyph, found.index)}
    ) else
        @{matched = false, glyph = glyph}
end

(* The one lift of the plain glyph of the faces below: the callers (the run engine) hold glyph IDs as
   plain ints. *)
implement gsub_single_query_bound{n,m}(b, info, glyph) = query_at{n,m}(b, info, airlock_int(glyph))
