#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_ligation_lookup_holder.sats"
staload "data_font/opentype/ligation_lookup/ot_ligation_lookup.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/core/glyph_ligation_contracts.sats"
#include "font/opentype/lookup_holder/ot_ligation_lookup_holder.hats"

fun ot_ligation_lookup_parse_t(b: !Buf, span: OtSpan, glyphs: int): OtLigationLookupRead = let
    val () = buf_index_borrow(b)
    val r = ot_ligation_lookup_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ot_ligation_lookup_query_t{c:nat}(
    b: !Buf,
    t: !OtLigationLookup,
    input: !BufN(c),
    count: int,
    start: int,
    remaining: &WorkLeft >> WorkLeft
): GsubLigatureMatch = let
    val () = buf_index_borrow(b)
    val r = ot_ligation_lookup_query(b, t, input, count, start, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_pass_ligation_t_bound{nb:nat}(
    b: !BufN(nb),
    t: !OtLigationLookup,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = m
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_pass_ligation(b, t, inner_, run, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_pass_ligation(b, t, h_, run, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_pass_ligation_t(
    b: !Buf,
    t: !OtLigationLookup,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_ligation_t_bound(b, t, m, run, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun checked(b: !Buf, m: !GlyphMetadata, expected: int, live: int): Nat =
    case+ ot_ligation_lookup_parse_t(b, ot_fixture_span(b), 128) of
    | ~LigationLookupRejected(e) => 1
    | ~LigationLookupAccepted(t) => let
            var errors: Nat = 0
            val input = run_test_indices(10, 11)
            var remaining: WorkLeft = 1024
            val q = ot_ligation_lookup_query_t(b, t, input, 2, 0, remaining)
            val+ ~GlyphPassResult(run, status, visited, matches) = glyph_pass_ligation_t(
                b,
                t,
                m,
                ligation_test_run("000A 000B", errors),
                @{kind = GlyphAll(), mask = 0u}
            )
            val v = glyph_run_query(run, 0)
            and meta = glyph_run_meta(run)
            val ready =
                case+ status of
                | GlyphPassApplied() => true
                | GlyphPassDomain() => false
                | GlyphPassReference() => false
                | GlyphPassCapacity() => false
                | GlyphPassContextSet() => false
                | GlyphPassContextRule() => false
                | GlyphPassContextAction() => false
                | GlyphPassSequence() => false
                | GlyphPassLigatureTable() => false
                | GlyphPassLigatureOffset() => false
                | GlyphPassLigatureRule() => false
            val ok =
                ready
                    andalso q.result.matched
                    andalso ieq(q.result.glyph, expected)
                    andalso ieq(v.core.glyph, expected)
                    andalso ieq(meta.live, live)
                    andalso ieq(matches, 1)
                    andalso ieq(ot_ligation_lookup_maximum(t), 2)
            val () = bufn_free(input)
            and () = glyph_run_dispose(run)
            and () = ot_ligation_lookup_dispose(t)
        in
            (errors + test_miss(ok))
        end

fun offset_outside(status: GlyphPassStatus): bool =
    case+ status of
    | GlyphPassLigatureOffset() => true
    | GlyphPassApplied() => false
    | GlyphPassDomain() => false
    | GlyphPassReference() => false
    | GlyphPassCapacity() => false
    | GlyphPassContextSet() => false
    | GlyphPassContextRule() => false
    | GlyphPassContextAction() => false
    | GlyphPassSequence() => false
    | GlyphPassLigatureTable() => false
    | GlyphPassLigatureRule() => false

(* The offset of the first subtable's rule, the word at 26, changed after the parse: the run is refused for it. *)
fun damaged(b: !Buf, m: !GlyphMetadata): Nat =
    case+ ot_ligation_lookup_parse_t(b, ot_fixture_span(b), 128) of
    | ~LigationLookupRejected(e) => 1
    | ~LigationLookupAccepted(t) => let
            var errors: Nat = 0
            val () = ot_fixture_put16(b, 26, WORD16_MAX_VALUE)
            val+ ~GlyphPassResult(run, status, visited, matches) = glyph_pass_ligation_t(
                b,
                t,
                m,
                ligation_test_run("000A 000B", errors),
                @{kind = GlyphAll(), mask = 0u}
            )
            val () = ot_fixture_put16(b, 26, 4)
            val v = glyph_run_query(run, 0)
            val () = glyph_run_dispose(run)
            and () = ot_ligation_lookup_dispose(t)
        in
            errors + test_miss(offset_outside(status) andalso ieq(v.core.glyph, 10))
        end

fun rejected(b: !Buf): Nat =
    case+ ot_ligation_lookup_parse_t(b, ot_fixture_span(b), 128) of
    | ~LigationLookupRejected(e) => 0
    | ~LigationLookupAccepted(t) => let
            val () = ot_ligation_lookup_dispose(t)
        in
            1
        end

fun direct(m: !GlyphMetadata): Nat = let
    val b = ot_fixture_words(
        "0004 0008 0002 000A 0022 0001 0008 0001 000E 0001 0001 000A 0001 0004 000E 0002 000B 0001 0008 0001 000E 0001 0001 000A 0001 0004 000F 0002 000B"
    )
    val first = checked(b, m, 14, 1) + damaged(b, m)
    val () = ot_fixture_put16(b, 28, 10)
    and () = ot_fixture_put16(b, 30, 1)
    val identity = checked(b, m, 10, 2)
    val () = ot_fixture_put16(b, 52, 128)
    val invalid = rejected(b)
    val () = buf_free(b)
in
    first + identity + invalid
end

fun extended(m: !GlyphMetadata): Nat = let
    val b = ot_fixture_words(
        "0007 0008 0002 000A 002A 0001 0004 0000 0008 0001 0008 0001 000E 0001 0001 000A 0001 0004 000E 0002 000B 0001 0004 0000 0008 0001 0008 0001 000E 0001 0001 000A 0001 0004 000F 0002 000B"
    )
    val errors = checked(b, m, 14, 1)
    val () = ot_fixture_put16(b, 44, 1)
    val invalid = rejected(b)
    val () = buf_free(b)
in
    errors + invalid
end

implement ligation_test_cache() = let
    val b = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(b)
    val errors = direct(m) + extended(m)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
