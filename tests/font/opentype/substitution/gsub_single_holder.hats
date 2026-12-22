staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "font/opentype/substitution/gsub_single_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"

fun gsub_single_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): GsubSingleRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ gsub_single_parse_bound(b, span, g) of
        | ~SingleBoundRejected(e) => SingleRejected(e)
        | ~SingleBoundAccepted(info) => SingleAccepted(GsubSingle(bufn_capacity(b), info))
    ) else
        SingleRejected(ot_error(OtGlyphDomain(), span))
end

fun gsub_single_image_log{g:int}(glyph: int(g)): GsubSingleResult = let
    val () = println!("event=gsub_single status=rejected reason=image_shorter_than_table")
in
    @{matched = false, glyph = glyph}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun gsub_single_checked{n,m:nat}(
    b: !BufN(n),
    m: int(m),
    info: GsubSingleInfoOf(m),
    glyph: int
): GsubSingleResult = let
    val g = airlock_int(glyph)
in
    if m <= bufn_capacity(b) then (
        if g < 0 then
            @{matched = false, glyph = g}
        else if g > 65535 then
            @{matched = false, glyph = g}
        else
            gsub_single_query_bound{n,m}(b, info, g)
    ) else
        gsub_single_image_log(g)
end

(* No match leaves the input glyph unchanged, including out-of-domain queries. A subtable bound to a
   longer image than the one read answers a logged miss: never a read outside it. *)
fun gsub_single_query_n{nb:nat}(
    b: !BufN(nb),
    table: !GsubSingle,
    glyph: int
): GsubSingleResult = let
    val+ GsubSingle(m, info) = table
in
    gsub_single_checked(b, m, info, glyph)
end

fun gsub_single_query(b: !Buf, table: !GsubSingle, glyph: int): GsubSingleResult = let
    val () = buf_index_borrow(b)
    val r = gsub_single_query_n(b, table, glyph)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gsub_single_dispose(table: GsubSingle): void = let
    val+ ~GsubSingle(m, info) = table
in
    ()
end
