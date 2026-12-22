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

fun expect(v: GlyphNeighbor, node: GlyphLinkId, glyph: int): Nat =
    case+ v.status of
    | NeighborFound() =>
        if ieq(v.node, node) andalso ieq(v.core.glyph, glyph) then
            0
        else
            1
    | NeighborEnd() => 1
    | NeighborDomain() => 1
    | NeighborReference() => 1
    | NeighborNode() => 1

fun ended(v: GlyphNeighbor): Nat =
    case+ v.status of
    | NeighborFound() => 1
    | NeighborEnd() => if ieq(v.node, ~1) then 0 else 1
    | NeighborDomain() => 1
    | NeighborReference() => 1
    | NeighborNode() => 1

fun one(
    b: !Buf,
    m: !GlyphMetadata,
    run: !GlyphRun(1),
    raw: Int,
    node: GlyphLinkId,
    travel: GlyphTravel,
    found: GlyphLinkId,
    glyph: int
): Nat =
    case+ ot_lookup_flags_of(raw) of
    | ~FlagsRejected(e) => 1
    | ~FlagsAccepted(f) => expect(glyph_neighbor_t(b, m, run, f, 0, node, travel), found, glyph)

fun end_at(
    b: !Buf,
    m: !GlyphMetadata,
    run: !GlyphRun(1),
    raw: Int,
    node: GlyphLinkId,
    travel: GlyphTravel
): Nat =
    case+ ot_lookup_flags_of(raw) of
    | ~FlagsRejected(e) => 1
    | ~FlagsAccepted(f) => ended(glyph_neighbor_t(b, m, run, f, 0, node, travel))

fun ordered(b: !Buf, m: !GlyphMetadata, run: !GlyphRun(1)): Nat =
    one(b, m, run, 8, 1, GlyphForward(), 3, 13)
        + one(b, m, run, 9, 1, GlyphForward(), 3, 13)
        + one(b, m, run, 8, 3, GlyphBackward(), 1, 11)
        + one(b, m, run, 4, 1, GlyphForward(), 2, 12)
        + one(b, m, run, 2, 0, GlyphForward(), 1, 11)
        + end_at(b, m, run, 2, 1, GlyphBackward())
        + one(b, m, run, 14, 0, GlyphForward(), 3, 13)
        + one(b, m, run, 14, 3, GlyphForward(), 4, 14)
        + end_at(b, m, run, 14, 4, GlyphForward())
        + one(b, m, run, 528, 3, GlyphBackward(), 2, 12)
        + end_at(b, m, run, 528, 4, GlyphForward())

implement lookup_test_neighbors() = let
    val b = lookup_test_fixture(0)
    val m = lookup_test_metadata(b, 3, 128)
    val run = pass_test_run(6)
    val errors = ordered(b, m, run)
    val () = glyph_run_dispose(run)
    and () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end
