#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/pass/glyph_pass_lookup.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_single_lookup_holder.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
staload "font/glyph/core/glyph_lookup_contracts.sats"
#include "font/opentype/lookup_holder/ot_single_lookup_holder.hats"

fun glyph_pass_lookup_t_bound{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSingleLookup,
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_pass_lookup(b, lookup, inner_, run, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_pass_lookup(b, lookup, h_, run, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_pass_lookup_t(
    b: !Buf,
    lookup: !OtSingleLookup,
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_lookup_t_bound(b, lookup, metadata, run, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun one(raw: int, matches: int, expected: string, selection: GlyphSelection): Nat = let
    val b = lookup_test_fixture(raw)
    val metadata = lookup_test_metadata(b, 3, 128)
    and table = lookup_test_table(b, 128)
    var errors: Nat = 0
    val run = pass_test_take(
        glyph_pass_lookup_t(b, table, metadata, pass_test_run(6), selection),
        6,
        matches,
        errors
    )
    val () = errors := (errors + (lookup_test_glyphs(run, expected)))
    val () = glyph_run_dispose(run)
    and () = ot_single_lookup_dispose(table)
    and () = glyph_metadata_dispose(metadata)
    val () = buf_free(b)
in
    errors
end

fun repeated(): Nat = let
    val b = lookup_test_fixture(8)
    val metadata = lookup_test_metadata(b, 3, 128)
    and table = lookup_test_table(b, 128)
    var errors: Nat = 0
    val first = pass_test_take(
        glyph_pass_lookup_t(b, table, metadata, pass_test_run(6), @{kind = GlyphAll(), mask = 0u}),
        6,
        4,
        errors
    )
    val second = pass_test_take(
        glyph_pass_lookup_t(b, table, metadata, first, @{kind = GlyphAll(), mask = 0u}),
        6,
        2,
        errors
    )
    val () = errors := (errors + (lookup_test_glyphs(second, "000C 000C 000C 000F 000F 000F")))
    val () = glyph_run_dispose(second)
    and () = ot_single_lookup_dispose(table)
    and () = glyph_metadata_dispose(metadata)
    val () = buf_free(b)
in
    errors
end

implement lookup_test_filters() = let
    val all: GlyphSelection = @{kind = GlyphAll(), mask = 0u}
in
    one(0, 6, "000B 000C 000D 000E 000F 0010", all)
        + one(2, 5, "000A 000C 000D 000E 000F 0010", all)
        + one(4, 5, "000B 000B 000D 000E 000F 0010", all)
        + one(8, 4, "000B 000C 000C 000E 000F 000F", all)
        + one(14, 2, "000A 000B 000C 000E 000F 000F", all)
        + one(256, 5, "000B 000C 000D 000E 000F 000F", all)
        + one(16, 5, "000B 000C 000D 000E 000F 000F", all)
        + one(528, 5, "000B 000C 000D 000E 000F 000F", all)
        + one(536, 4, "000B 000C 000C 000E 000F 000F", all)
        + one(8, 2, "000A 000C 000C 000E 000E 000F", @{kind = GlyphMasked(), mask = 2u})
        + repeated()
end
