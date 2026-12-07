#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_single_lookup_holder.sats"
staload "data_font/glyph/pass/glyph_pass_lookup.sats"
#include "font/opentype/lookup_holder/ot_single_lookup_holder.hats"
#include "font/glyph/pass/glyph_pass_single_holder.hats"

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

fun glyph_pass_single_t(
    b: !Buf,
    table: !GsubSingle,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_single(b, table, run, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun font_run_failed(): GlyphRun(1) = anth_die_box()

fun nominal(glyphs: int, input: int, errors: &Nat >> _): GlyphRun(1) =
    case+ glyph_run_make(3, ot_fixture_glyph(glyphs), 4, 2) of
    | ~GlyphRunRejected(status) => font_run_failed()
    | ~GlyphRunCreated(run) => let
            val first = run_test_take(
                glyph_run_append(
                    run,
                    @{
                        glyph = ot_fixture_glyph(input),
                        scalar = 1576,
                        sourceStart = 0,
                        sourceEnd = 2,
                        cluster = 0,
                        mask = 1u
                    }
                ),
                run_test_updated,
                errors
            )
            val second = run_test_take(
                glyph_run_append(
                    first,
                    @{
                        glyph = ot_fixture_glyph(input),
                        scalar = 305,
                        sourceStart = 2,
                        sourceEnd = 4,
                        cluster = 1,
                        mask = 2u
                    }
                ),
                run_test_updated,
                errors
            )
        in
            glyph_run_substitute(second)
        end

fun inspect(run: !GlyphRun(1), first: int, second: int): Nat = let
    val a = glyph_run_query(run, 0)
    and b = glyph_run_query(run, 1)
    val ok =
        ieq(a.core.glyph, first)
            andalso ieq(b.core.glyph, second)
            andalso ieq(a.core.scalar, 1576)
            andalso ieq(b.core.scalar, 305)
            andalso ieq(a.core.sourceStart, 0)
            andalso ieq(a.core.sourceEnd, 2)
            andalso ieq(b.core.sourceStart, 2)
            andalso ieq(b.core.sourceEnd, 4)
            andalso ieq(b.core.cluster, 1)
in
    if ok then 0 else 1
end

implement pass_font_run(b, t, glyphs, input, output) = let
    var errors: Nat = 0
    val all = pass_test_take(
        glyph_pass_single_t(b, t, nominal(glyphs, input, errors), @{kind = GlyphAll(), mask = 0u}),
        2,
        2,
        errors
    )
    val () = errors := (errors + (inspect(all, output, output)))
    val () = glyph_run_dispose(all)
    val masked = pass_test_take(
        glyph_pass_single_t(
            b,
            t,
            nominal(glyphs, input, errors),
            @{kind = GlyphMasked(), mask = 1u}
        ),
        2,
        1,
        errors
    )
    val () = errors := (errors + (inspect(masked, output, input)))
    val () = glyph_run_dispose(masked)
in
    errors
end

implement pass_font_lookup(b, t, metadata, glyphs, input, output) = let
    var errors: Nat = 0
    val all = pass_test_take(
        glyph_pass_lookup_t(
            b,
            t,
            metadata,
            nominal(glyphs, input, errors),
            @{kind = GlyphAll(), mask = 0u}
        ),
        2,
        2,
        errors
    )
    val () = errors := (errors + (inspect(all, output, output)))
    val () = glyph_run_dispose(all)
    val masked = pass_test_take(
        glyph_pass_lookup_t(
            b,
            t,
            metadata,
            nominal(glyphs, input, errors),
            @{kind = GlyphMasked(), mask = 1u}
        ),
        2,
        1,
        errors
    )
    val () = errors := (errors + (inspect(masked, output, input)))
    val () = glyph_run_dispose(masked)
in
    errors
end
