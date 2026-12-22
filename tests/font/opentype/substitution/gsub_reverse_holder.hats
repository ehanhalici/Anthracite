staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/substitution/gsub_reverse.sats"
staload "font/opentype/substitution/gsub_reverse_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"

fun gsub_reverse_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): GsubReverseRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ gsub_reverse_parse_bound(b, span, g) of
        | ~ReverseBoundRejected(e) => ReverseRejected(e)
        | ~ReverseBoundAccepted(t) => ReverseAccepted(GsubReverse(bufn_capacity(b), t))
    ) else
        ReverseRejected(ot_error(OtGlyphDomain(), span))
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun gsub_reverse_image_fits{nb,m:nat}(b: !BufN(nb), m: int(m)): bool(m <= nb) =
    m <= bufn_capacity(b)

fun gsub_reverse_image_log(): GsubSingleResult = let
    val () = println!("event=reverse_match status=rejected reason=image_shorter_than_table")
in
    @{matched = false, glyph = 0}
end

(* The test passes count and start as plain ints: a window that does not fit the column (start inside
   count, 4 * count bytes) is a no-match, as the library answered before its query was typed. *)
fun gsub_reverse_match_window{nb,m,c:nat | m <= nb}(
    b: !BufN(nb),
    table: !GsubReverseOf(m),
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult = let
    val miss: GsubSingleResult = @{matched = false, glyph = 0}
    val k = airlock_int(count)
    and s = airlock_int(start)
in
    if k < 0 then
        miss
    else if s < 0 then
        miss
    else if s >= k then
        miss
    else if k > 268435455 then
        miss
    else if 4 * k <= bufn_capacity(input) then
        gsub_reverse_match_bound(b, table, input, k, s)
    else
        miss
end

fun gsub_reverse_match_held{nb,m,c:nat}(
    b: !BufN(nb),
    m: int(m),
    table: !GsubReverseOf(m),
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult =
    if gsub_reverse_image_fits(b, m) then
        gsub_reverse_match_window{nb,m,c}(b, table, input, count, start)
    else
        gsub_reverse_image_log()

fun gsub_reverse_match_n{nb,c:nat}(
    b: !BufN(nb),
    table: !GsubReverse,
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult = let
    val+ GsubReverse(m, inner) = table
in
    gsub_reverse_match_held(b, m, inner, input, count, start)
end

fun gsub_reverse_match{c:nat}(
    b: !Buf,
    table: !GsubReverse,
    input: !BufN(c),
    count: int,
    start: int
): GsubSingleResult = let
    val () = buf_index_borrow(b)
    val r = gsub_reverse_match_n(b, table, input, count, start)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gsub_reverse_dispose(table: GsubReverse): void = let
    val+ ~GsubReverse(m, inner) = table
in
    gsub_reverse_dispose_of(inner)
end
