#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_sequence_lookup_holder.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
staload "font/glyph/core/glyph_sequence_contracts.sats"
#include "font/opentype/lookup_holder/ot_sequence_lookup_holder.hats"

fun glyph_pass_multiple_t_bound{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(2),
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_pass_multiple(b, lookup, inner_, run, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_pass_multiple(b, lookup, h_, run, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_pass_multiple_t(
    b: !Buf,
    lookup: !OtSequenceLookup(2),
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_multiple_t_bound(b, lookup, metadata, run, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_pass_alternate_t_bound{nb:nat}(
    b: !BufN(nb),
    lookup: !OtSequenceLookup(3),
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection,
    choice: Nat
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_pass_alternate(b, lookup, inner_, run, selection, choice)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_pass_alternate(b, lookup, h_, run, selection, choice)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_pass_alternate_t(
    b: !Buf,
    lookup: !OtSequenceLookup(3),
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection,
    choice: Nat
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_alternate_t_bound(b, lookup, metadata, run, selection, choice)
    val () = buf_unindex_borrow(b)
in
    r
end

fun outputs{n:nat} .<n>. (
    left: int(n),
    b: !Buf,
    run: !GlyphRun(1),
    oracle: !Buf,
    at: int,
    node: GlyphLinkId,
    i: int,
    acc: Nat
): Nat =
    if left = 0 then
        (acc + test_miss(ieq(node, ~1)))
    else let
        val v = glyph_run_query(run, node)
        val expected = ot_fixture_read16(oracle, (at + (i * 2)))
        val errors = seq_test_core(run, node, expected, 0)
    in
        outputs(left - 1, b, run, oracle, at, v.links.next, (i + 1), (acc + errors))
    end

implement seq_font_multiple(b, t, m, glyphs, input, oracle, at, count) = let
    var errors: Nat = 0
    val view = ot_multiple_lookup_query(b, t, input)
    val run = pass_test_take(
        glyph_pass_multiple_t(
            b,
            t,
            m,
            seq_test_nominal(glyphs, input, 1, errors),
            @{kind = GlyphAll(), mask = 0u}
        ),
        1,
        1,
        errors
    )
    val out_n = airlock_int(count)
    val out_e = (
        if out_n >= 0 then
            outputs(out_n, b, run, oracle, at, 0, 0, 0)
        else
            1
    ): Nat
    val () = errors := (errors + (out_e))
    val meta = glyph_run_meta(run)
    val () =
        if gsub_sequence_matched(view.found)
            andalso ieq(view.count, count)
            andalso ieq(meta.live, count)
        then
            ()
        else
            errors := errors + 1
    val () = glyph_run_dispose(run)
in
    errors
end

fun alternate(
    b: !Buf,
    t: !OtSequenceLookup(3),
    m: !GlyphMetadata,
    glyphs: int,
    input: int,
    choice: Nat,
    expected: int
): Nat = let
    var errors: Nat = 0
    val r = ot_alternate_lookup_query(b, t, input, choice)
    val run = pass_test_take(
        glyph_pass_alternate_t(
            b,
            t,
            m,
            seq_test_nominal(glyphs, input, 1, errors),
            @{kind = GlyphAll(), mask = 0u},
            choice
        ),
        1,
        1,
        errors
    )
    val () = errors := errors + seq_test_core(run, 0, expected, 0)
    val () =
        if gsub_sequence_matched(r.found) andalso ieq(r.glyph, expected) then
            ()
        else
            errors := errors + 1
    val () = glyph_run_dispose(run)
in
    errors
end

fun choices{n:nat} .<n>. (
    left: int(n),
    b: !Buf,
    t: !OtSequenceLookup(3),
    m: !GlyphMetadata,
    glyphs: int,
    input: int,
    oracle: !Buf,
    at: int,
    i: Nat,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else
        choices(
            left - 1,
            b,
            t,
            m,
            glyphs,
            input,
            oracle,
            at,
            (i + 1),
            (acc
                + alternate(
                    b,
                    t,
                    m,
                    glyphs,
                    input,
                    (i + 1),
                    ot_fixture_read16(oracle, (at + (i * 2)))
                ))
        )

implement seq_font_alternate(b, t, m, glyphs, input, oracle, at, count) = let
    val n = airlock_int(count)
in
    if n >= 0 then
        choices(n, b, t, m, glyphs, input, oracle, at, 0, 0)
    else
        1
end
