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
#include "font/opentype/lookup_holder/ot_sequence_lookup_holder.hats"

fun glyph_metadata_parse_t(b: !Buf, gdef: OtChild, font: int, glyphs: int): GlyphMetadataRead = let
    val () = buf_index_borrow(b)
    val r = glyph_metadata_parse(b, gdef, font, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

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

fun seq_metadata_failed(): GlyphMetadata = anth_die_box()

fun seq_lookup_failed{kind:int}(): OtSequenceLookup(kind) = anth_die_box()

fun seq_run_failed(): GlyphRun(1) = anth_die_box()

implement seq_test_fixture() =
    ot_fixture_words(
        "0002 0000 0002 000A 0020 0001 0008 0001 000E 0001 0001 000A 0003 000B 0000 000B 0001 0008 0001 000E 0001 0001 000B 0002 000C 000D"
    )

implement seq_test_metadata(b, font, glyphs) =
    case+ glyph_metadata_parse_t(
        b,
        @{kind = ChildMissing(), span = @{offset = 0, length = 0}},
        font,
        glyphs
    ) of
    | ~GlyphMetadataRejected(e) => seq_metadata_failed()
    | ~GlyphMetadataAccepted(m) => m

implement seq_test_table(b, d) =
    case+ ot_sequence_lookup_parse_t(b, ot_fixture_span(b), 128, d) of
    | ~SequenceLookupRejected(e) => seq_lookup_failed()
    | ~SequenceLookupAccepted(t) => t

fun append{n:nat} .<n>. (
    left: int(n),
    run: GlyphRun(0),
    input: natLte(65535),
    i: Nat,
    errors: &Nat >> _
): GlyphRun(0) =
    if left = 0 then
        run
    else let
        val seed: GlyphSeed = @{
            glyph = input,
            scalar = if ieq(imod(i, 2), 0) then 1576 else 305,
            sourceStart = i * 2,
            sourceEnd = (i + 1) * 2,
            cluster = i,
            mask = if ieq(imod(i, 2), 0) then 1u else 2u
        }
        val next = run_test_take(glyph_run_append(run, seed), run_test_updated, errors)
    in
        append(left - 1, next, input, (i + 1), errors)
    end

implement seq_test_nominal(glyphs, input, count, errors) = let
    val n = airlock_int(count)
in
    if n >= 0 then (
        case+ glyph_run_make(3, ot_fixture_glyph(glyphs), imul(count, 2), count) of
        | ~GlyphRunRejected(status) => seq_run_failed()
        | ~GlyphRunCreated(run) =>
            glyph_run_substitute(append(n, run, ot_fixture_glyph(input), 0, errors))
    ) else let
        val () = println!("event=test_fixture status=rejected reason=negative_count")
    in
        seq_run_failed()
    end
end

implement seq_test_core_cluster(run, node, glyph, source, cluster) = let
    val v = glyph_run_query(run, node)
    val found =
        case+ v.kind of
        | GlyphPresent() => true
        | GlyphMissing() => false
    val mask: uint = if ieq(imod(source, 2), 0) then 1u else 2u
    val ok =
        found
            andalso ieq(v.core.glyph, glyph)
            andalso ieq(v.core.sourceStart, imul(source, 2))
            andalso ieq(v.core.sourceEnd, imul((source + 1), 2))
            andalso ieq(v.core.cluster, cluster)
            andalso ieq(v.core.scalar, if ieq(imod(source, 2), 0) then 1576 else 305)
            andalso g0uint_eq_uint(v.core.mask, mask)
in
    if ok then 0 else 1
end

implement seq_test_core(run, node, glyph, source) =
    seq_test_core_cluster(run, node, glyph, source, source)

fun list{n:nat} .<n>. (
    left: int(n),
    run: !GlyphRun(1),
    expected: !Buf,
    node: int,
    previous: int,
    i: int,
    acc: Nat
): Nat =
    if left = 0 then
        acc
            + (let
                val meta = glyph_run_meta(run)
            in
                test_miss(ieq(node, ~1) andalso ieq(meta.tail, previous))
            end)
    else let
        val v = glyph_run_query(run, node)
        val found =
            case+ v.kind of
            | GlyphPresent() => true
            | GlyphMissing() => false
        val ok =
            found
                andalso ieq(v.core.glyph, ot_fixture_read16(expected, imul(i, 2)))
                andalso ieq(v.links.previous, previous)
    in
        list(left - 1, run, expected, v.links.next, node, (i + 1), (acc + test_miss(ok)))
    end

implement seq_test_list(run, s) = let
    val expected = ot_fixture_words(s)
    val count = idiv(isub(buf_len(expected), 8), 2)
    and meta = glyph_run_meta(run)
    val list_n = airlock_int(count)
    val errors = (
        if list_n >= 0 then
            list(list_n, run, expected, meta.head, ~1, 0, 0)
        else
            1
    ): Nat
    val () = buf_free(expected)
in
    (errors + test_miss(ieq(meta.live, count)))
end
