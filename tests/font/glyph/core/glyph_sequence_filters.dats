#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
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
staload "data_font/glyph/pass/glyph_pass_sequence.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_sequence_lookup_holder.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/pass/glyph_pass_contracts.sats"
staload "font/glyph/core/glyph_sequence_contracts.sats"
staload "font/glyph/core/glyph_lookup_contracts.sats"
#include "font/opentype/lookup_holder/ot_sequence_lookup_holder.hats"

fun ot_sequence_lookup_parse_t{kind:int}(
    b: !Buf,
    span: OtSpan,
    glyphs: int,
    domain: GsubSequenceDomain(kind)
): OtSequenceLookupRead(kind) = let
    val () = buf_index_borrow(b)
    val r = ot_sequence_lookup_parse(b, span, glyphs, domain)
    val () = buf_unindex_borrow(b)
in
    r
end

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

fun fixture(flags: int): Buf = let
    val b = ot_fixture_words(
        "0001 0002 000E 0000 0000 0020 002E 0001 000A 0006 0001 0002 0003 0004 0000 0003 0001 000C 0004 0001 0000 0000 0002 0001 0001 0000 0008 0001 0001 000C 0002 0000 0001 000A 0000 0001 0012 0006 0022 0022 0022 0022 0022 0022 0001 0006 000A 000B 000C 000D 000E 000F 0002 0014 0015"
    )
    val () = ot_fixture_put16(b, 62, flags)
in
    b
end

fun filter_table_failed(): OtSequenceLookup(2) = anth_die_box()

fun table(b: !Buf): OtSequenceLookup(2) =
    case+ ot_sequence_lookup_parse_t(
        b,
        @{offset = 68, length = isub(buf_len(b), 68)},
        128,
        GsubMultiple()
    ) of
    | ~SequenceLookupRejected(e) => filter_table_failed()
    | ~SequenceLookupAccepted(t) => t

fun seed{n,i:nat | i + n <= 1000} .<n>. (
    left: int(n),
    run: GlyphRun(1),
    i: int(i),
    errors: &Nat >> _
): GlyphRun(1) =
    if left = 0 then
        run
    else
        seed(
            left - 1,
            run_test_take(glyph_run_single(run, i, (10 + i)), run_test_updated, errors),
            (i + 1),
            errors
        )

fun rows{n:nat} .<n>. (
    left: int(n),
    run: !GlyphRun(1),
    read_bits: int,
    i: int,
    newId: int,
    node: int,
    previous: int,
    acc: Nat
): Nat =
    if left = 0 then
        (acc + test_miss(ieq(node, ~1)))
    else let
        val matched = ine(imod(read_bits, 2), 0)
        val first = glyph_run_query(run, i)
        and second = glyph_run_query(run, newId)
        val a = seq_test_core(run, i, if matched then 20 else (10 + i), i)
        val c = (
            if matched then
                seq_test_core(run, newId, 21, i)
            else
                0
        ): Nat
        val linked =
            ieq(node, i)
                andalso ieq(first.links.previous, previous)
                andalso (not(matched)
                    orelse (ieq(first.links.next, newId) andalso ieq(second.links.previous, i)))
        val next =
            if matched then
                second.links.next
            else
                first.links.next
        val prev = if matched then newId else i
    in
        rows(
            left - 1,
            run,
            idiv(read_bits, 2),
            (i + 1),
            iadd(newId, if matched then 1 else 0),
            next,
            prev,
            acc + a + c + test_miss(linked)
        )
    end

fun one(flags: int, read_bits: int, matches: int, selection: GlyphSelection): Nat = let
    val b = fixture(flags)
    val m = lookup_test_metadata(b, 3, 128)
    and t = table(b)
    var errors: Nat = 0
    val input = seed(6, seq_test_nominal(128, 10, 6, errors), 0, errors)
    val run = pass_test_take(glyph_pass_multiple_t(b, t, m, input, selection), 6, matches, errors)
    val () = errors := errors + rows(6, run, read_bits, 0, 6, 0, ~1, 0)
    val meta = glyph_run_meta(run)
    val () =
        if ieq(meta.used, (6 + matches)) andalso ieq(meta.live, meta.used) then
            ()
        else
            errors := errors + 1
    val () = glyph_run_dispose(run)
    and () = ot_sequence_lookup_dispose(t)
    and () = glyph_metadata_dispose(m)
    and () = buf_free(b)
in
    errors
end

implement seq_test_filters() = let
    val all: GlyphSelection = @{kind = GlyphAll(), mask = 0u}
in
    one(0, 63, 6, all)
        + one(2, 62, 5, all)
        + one(4, 61, 5, all)
        + one(8, 27, 4, all)
        + one(14, 24, 2, all)
        + one(256, 31, 5, all)
        + one(16, 31, 5, all)
        + one(528, 31, 5, all)
        + one(536, 27, 4, all)
        + one(8, 10, 2, @{kind = GlyphMasked(), mask = 2u})
end
