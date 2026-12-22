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
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
staload "font/glyph/core/glyph_lookup_contracts.sats"
#include "font/glyph/run/glyph_run_ligate.hats"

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

fun sparse(errors: &Nat >> _): GlyphRun(1) = let
    val outputs = run_test_outputs(20, 21)
    val first =
        run_test_take(glyph_run_multiple(pass_test_run(6), 0, outputs, 2), run_test_updated, errors)
    val nodes = run_test_nodes(1, 3)
    val second = run_test_take(glyph_run_ligate(first, nodes, 2, 22), run_test_updated, errors)
    val () = bufn_free(outputs)
    and () = bufn_free(nodes)
in
    second
end

fun inspect(b: !Buf, m: !GlyphMetadata, run: !GlyphRun(1), f: OtLookupFlags): Nat = let
    val first = glyph_neighbor_t(b, m, run, f, 0, 0, GlyphForward())
    val gap = glyph_neighbor_t(b, m, run, f, 0, 1, GlyphForward())
    val reverse = glyph_neighbor_t(b, m, run, f, 0, 4, GlyphBackward())
    val removed = glyph_neighbor_t(b, m, run, f, 0, 3, GlyphForward())
    val gone: bool =
        case+ removed.status of
        | NeighborNode() => true
        | NeighborFound() => false
        | NeighborEnd() => false
        | NeighborDomain() => false
        | NeighborReference() => false
    val ok =
        ieq(first.node, 6)
            andalso ieq(first.core.glyph, 21)
            andalso ieq(gap.node, 4)
            andalso ieq(reverse.node, 1)
            andalso ieq(reverse.core.glyph, 22)
            andalso gone
in
    test_miss(ok)
end

implement lookup_test_neighbor_sparse() = let
    val b = lookup_test_fixture(0)
    val m = lookup_test_metadata(b, 3, 128)
    var errors: Nat = 0
    val run = sparse(errors)
    val extra = (
        case+ ot_lookup_flags_of(8) of
        | ~FlagsRejected(e) => 1
        | ~FlagsAccepted(f) => inspect(b, m, run, f)
    ): Nat
    val () = glyph_run_dispose(run)
    and () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors + extra
end
