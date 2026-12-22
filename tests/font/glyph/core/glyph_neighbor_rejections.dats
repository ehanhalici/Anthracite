#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"
staload "data_font/glyph/core/glyph_neighbor.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
staload "font/glyph/core/glyph_lookup_contracts.sats"

fun glyph_neighbor_t_bound{phase:int}{nb:nat}(
    b: !BufN(nb),
    metadata: !GlyphMetadata,
    run: !GlyphRun(phase),
    flags: OtLookupFlags,
    set: int,
    node: GlyphLinkId,
    travel: GlyphTravel
): GlyphNeighbor = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_neighbor(b, inner_, run, flags, ot_fixture_glyph(set), node, travel)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_neighbor(b, h_, run, flags, ot_fixture_glyph(set), node, travel)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_neighbor_t{phase:int}(
    b: !Buf,
    metadata: !GlyphMetadata,
    run: !GlyphRun(phase),
    flags: OtLookupFlags,
    set: int,
    node: GlyphLinkId,
    travel: GlyphTravel
): GlyphNeighbor = let
    val () = buf_index_borrow(b)
    val r = glyph_neighbor_t_bound(b, metadata, run, flags, set, node, travel)
    val () = buf_unindex_borrow(b)
in
    r
end

fun inspect(b: !Buf, m: !GlyphMetadata, run: !GlyphRun(1), f: OtLookupFlags): Nat = let
    val invalid = glyph_neighbor_t(b, m, run, f, 0, 6, GlyphForward())
    val negative = glyph_neighbor_t(b, m, run, f, 0, ~1, GlyphBackward())
    val reference = glyph_neighbor_t(b, m, run, f, 1, 0, GlyphForward())
    val bad_node: bool =
        case+ invalid.status of
        | NeighborNode() => true
        | NeighborFound() => false
        | NeighborEnd() => false
        | NeighborDomain() => false
        | NeighborReference() => false
    val bad_negative: bool =
        case+ negative.status of
        | NeighborNode() => true
        | NeighborFound() => false
        | NeighborEnd() => false
        | NeighborDomain() => false
        | NeighborReference() => false
    val bad_reference: bool =
        case+ reference.status of
        | NeighborReference() => true
        | NeighborFound() => false
        | NeighborEnd() => false
        | NeighborDomain() => false
        | NeighborNode() => false
in
    if bad_node andalso bad_negative andalso bad_reference then
        0
    else
        1
end

fun foreign(b: !Buf, run: !GlyphRun(1), f: OtLookupFlags): Nat = let
    val m = lookup_test_metadata(b, 4, 128)
    val result = glyph_neighbor_t(b, m, run, f, 0, 0, GlyphForward())
    val rejected: bool =
        case+ result.status of
        | NeighborDomain() => true
        | NeighborFound() => false
        | NeighborEnd() => false
        | NeighborReference() => false
        | NeighborNode() => false
    val () = glyph_metadata_dispose(m)
in
    if rejected then 0 else 1
end

implement lookup_test_neighbor_rejections() = let
    val b = lookup_test_fixture(0)
    val m = lookup_test_metadata(b, 3, 128)
    val run = pass_test_run(6)
    val errors = (
        case+ ot_lookup_flags_of(16) of
        | ~FlagsRejected(e) => 1
        | ~FlagsAccepted(f) => inspect(b, m, run, f) + foreign(b, run, f)
    ): Nat
    val positioned = glyph_run_position(run)
    val phase_errors = (
        case+ ot_lookup_flags_of(8) of
        | ~FlagsRejected(e) => 1
        | ~FlagsAccepted(f) => let
                val result = glyph_neighbor_t(b, m, positioned, f, 0, 1, GlyphForward())
            in
                test_miss(ieq(result.node, 3) andalso ieq(result.core.glyph, 13))
            end
    ): Nat
    val () = glyph_run_dispose(positioned)
    and () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors + phase_errors
end
