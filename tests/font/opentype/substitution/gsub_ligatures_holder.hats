staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"
staload "data_font/opentype/substitution/gsub_ligature_info.sats"
staload "font/opentype/substitution/gsub_ligatures_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"
#include "font/opentype/ot_query_window.hats"
#include "font/opentype/ot_query_glyphs.hats"

fun gsub_ligatures_parse{nb:nat}(b: !BufN(nb), span: OtSpan, glyphs: int): GsubLigaturesRead = let
    val g = ot_glyph_domain_of(glyphs)
in
    if g > 0 then (
        case+ gsub_ligatures_parse_bound(b, span, g) of
        | ~LigaturesBoundRejected(e) => LigaturesRejected(e)
        | ~LigaturesBoundAccepted(info) => LigaturesAccepted(GsubLigatures(info))
    ) else
        LigaturesRejected(ot_error(OtGlyphDomain(), span))
end

(* A subtable bound to more bytes than the image holds is rejected as out of bounds, never read. *)
fun gsub_ligatures_validated{n,m:nat}(
    b: !BufN(n),
    info: GsubLigatureInfoOf(m),
    remaining: &WorkLeft >> WorkLeft
): Option_vt(OtError) =
    if info.image <= bufn_capacity(b) then let
        var maximum: natLte(65535) = 0
    in
        gsub_ligatures_validate_in{n,m}(b, info, remaining, maximum)
    end else
        Some_vt(ot_error(OtBounds(), info.span))

fun gsub_ligatures_validate(
    b: !Buf,
    info: GsubLigatureInfo,
    remaining: &WorkLeft >> WorkLeft
): Option_vt(OtError) = let
    val () = buf_index_borrow(b)
    val r = gsub_ligatures_validated(b, info, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

fun gsub_ligatures_missing(): GsubLigatureResult = @{matched = false, glyph = 0, components = 0}

fun gsub_ligatures_image_log(): GsubLigatureMatch = let
    val () = println!("event=ligature_match status=rejected reason=image_shorter_than_table")
in
    @{status = LigatureMiss(), result = gsub_ligatures_missing()}
end

(* The subtable was bound to the first m bytes of its image: read with fewer, it is a logged miss. *)
fun gsub_ligatures_queried{nb,c,m:nat}(
    b: !BufN(nb),
    info: GsubLigatureInfoOf(m),
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &WorkLeft >> WorkLeft
): GsubLigatureMatch =
    if info.image <= bufn_capacity(b) then (
        case+ ot_query_window(input, count, start) of
        | ~OtQueryWindowFits(k, s) => let
                val glyphs = ot_query_glyphs(input, k)
                val r = gsub_ligature_info_query_in(b, info, glyphs, k, s, remaining)
                val () = mem_array_free<natLte(65535)>(glyphs, i2sz(k))
            in
                r
            end
        | ~OtQueryWindowOutside() => @{status = LigatureMiss(), result = gsub_ligatures_missing()}
    ) else
        gsub_ligatures_image_log()

fun gsub_ligatures_query{c:nat}(
    b: !Buf,
    table: !GsubLigatures,
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &WorkLeft >> WorkLeft
): GsubLigatureMatch = let
    val+ GsubLigatures(info) = table
    val () = buf_index_borrow(b)
    val r = gsub_ligatures_queried(b, info, input, count, start, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

(* Input is logical-order uint32 glyph IDs, with contextual lookup flags already
   applied by the caller. The current/first input glyph is never filtered out.
   Rule order is font preference order; the first complete match wins. *)
fun gsub_ligatures_match{c:nat}(
    b: !Buf,
    table: !GsubLigatures,
    input: !BufN(c),
    count: int,
    start: int
): GsubLigatureResult = let
    var remaining: WorkLeft = OT_LIGATURE_MATCH_BUDGET
    val query = gsub_ligatures_query(b, table, input, count, start, remaining)
in
    case+ query.status of
    | LigatureHit() => query.result
    | LigatureMiss() => query.result
    | LigatureBudget() => gsub_ligatures_missing()
    | LigatureTableOutside() => gsub_ligatures_missing()
    | LigatureOffsetOutside() => gsub_ligatures_missing()
    | LigatureRuleOutside() => gsub_ligatures_missing()
end

fun gsub_ligatures_dispose(table: GsubLigatures): void = let
    val+ ~GsubLigatures(info) = table
in
    ()
end
