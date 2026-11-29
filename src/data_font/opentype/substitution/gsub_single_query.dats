#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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
   bound subtable); a slot outside the array is logged and leaves the glyph unchanged. *)
fun output{n,m:nat | m <= n}(b: !BufN(n), info: GsubSingleInfoOf(m), glyph: int, index: int): int =
    case+ info.encoding of
    | GsubDelta() => gsub_delta_add(glyph, info.delta)
    | GsubArray() => let
            val i = airlock_int(index)
        in
            if i < 0 then
                output_unbound(glyph)
            else if i >= info.count then
                output_unbound(glyph)
            else
                ot_u16n(b, info.span, info.head + 2 * i)
        end

implement gsub_single_query_bound{n,m}(b, info, glyph) = let
    val found = ot_coverage_index_bound{n,m}(b, info.coverage, glyph)
in
    if found.found then
        @{matched = true, glyph = output{n,m}(b, info, glyph, found.index)}
    else
        @{matched = false, glyph = glyph}
end

fun image_log(glyph: int): GsubSingleResult = let
    val () = println!("event=gsub_single status=rejected reason=image_shorter_than_table")
in
    @{matched = false, glyph = glyph}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun checked{n,m:nat}(
    b: !BufN(n),
    m: int(m),
    info: GsubSingleInfoOf(m),
    glyph: int
): GsubSingleResult =
    if m <= bufn_capacity(b) then
        gsub_single_query_bound{n,m}(b, info, glyph)
    else
        image_log(glyph)

implement gsub_single_query_n{nb}(b, table, glyph) = let
    val+ GsubSingle(m, info) = table
in
    checked(b, m, info, glyph)
end

implement gsub_single_query(b, table, glyph) = let
    val () = buf_index_borrow(b)
    val r = gsub_single_query_n(b, table, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gsub_single_dispose(table) = let
    val+ ~GsubSingle(m, info) = table
in
    ()
end
