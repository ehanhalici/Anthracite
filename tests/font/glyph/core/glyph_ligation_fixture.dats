#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligatures.sats"
#include "font/glyph/core/glyph_pass_ligature_holder.hats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/run/glyph_run_contracts.sats"
staload "font/glyph/core/glyph_ligation_contracts.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"

#include "font/glyph/core/glyph_metadata_door.hats"

fun gsub_ligatures_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubLigaturesRead = let
    val () = buf_index_borrow(b)
    val r = gsub_ligatures_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_pass_ligature_t_bound{nb:nat}(
    b: !BufN(nb),
    t: !GsubLigatures,
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    flags: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = metadata
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_pass_ligature(b, t, inner_, run, flags, set, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_pass_ligature(b, t, h_, run, flags, set, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_pass_ligature_t(
    b: !Buf,
    t: !GsubLigatures,
    metadata: !GlyphMetadata,
    run: GlyphRun(1),
    flags: OtLookupFlags,
    set: natLte(65535),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_ligature_t_bound(b, t, metadata, run, flags, set, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun ligation_metadata_failed(): GlyphMetadata = anth_die_box()

fun ligation_table_failed(): GsubLigatures = anth_die_box()

fun ligation_run_failed(): GlyphRun(1) = anth_die_box()

fun ligation_flags_failed(): int = anth_die_int()

implement ligation_test_flags(code) =
    case+ ot_lookup_flags_of(code) of
    | ~FlagsAccepted(f) => f
    | ~FlagsRejected(e) => let
            val _ = ligation_flags_failed()
        in
            @{
                rtl = false,
                ignoreBase = false,
                ignoreLigature = false,
                ignoreMarks = false,
                useMarkSet = false,
                attachment = 0
            }
        end

implement ligation_test_metadata_bytes() =
    ot_fixture_words("0001 0000 000C 0000 0000 0000 0001 000A 0006 0001 0001 0003 0003 0002 0002")

implement ligation_test_metadata(b) =
    case+ glyph_metadata_parse_t(b, @{kind = ChildPresent(), span = ot_fixture_span(b)}, 3, 128) of
    | ~GlyphMetadataAccepted(m) => m
    | ~GlyphMetadataRejected(e) => ligation_metadata_failed()

implement ligation_test_table(first, second, output) = let
    val b = ot_fixture_words("0001 0008 0001 000E 0001 0001 000A 0001 0004 000E 0002 000B")
    val () = ot_fixture_put16(b, 12, first)
    and () = ot_fixture_put16(b, 18, output)
    and () = ot_fixture_put16(b, 22, second)
in
    b
end

implement ligation_test_parse(b) =
    case+ gsub_ligatures_parse_t(b, ot_fixture_span(b), 128) of
    | ~LigaturesAccepted(t) => t
    | ~LigaturesRejected(e) => ligation_table_failed()

fun append{n:nat} .<n>. (
    left: int(n),
    run: GlyphRun(0),
    b: !Buf,
    i: Nat,
    errors: &Nat >> _
): GlyphRun(0) =
    if left = 0 then
        run
    else let
        val seed: GlyphSeed = @{
            glyph = ot_fixture_glyph(ot_fixture_read16(b, i * 2)),
            scalar = 1576,
            sourceStart = i * 2,
            sourceEnd = (i + 1) * 2,
            cluster = i,
            mask = 1u
        }
        val next = run_test_take(glyph_run_append(run, seed), run_test_updated, errors)
    in
        append(left - 1, next, b, i + 1, errors)
    end

fun run(b: !Buf, count: int, errors: &Nat >> _): GlyphRun(1) = let
    val n = airlock_int(count)
in
    if n >= 0 then (
        case+ glyph_run_make(3, 128, n * 2, n) of
        | ~GlyphRunRejected(e) => ligation_run_failed()
        | ~GlyphRunCreated(r) => glyph_run_substitute(append(n, r, b, 0, errors))
    ) else let
        val () = println!("event=test_fixture status=rejected reason=negative_count")
    in
        ligation_run_failed()
    end
end

implement ligation_test_run(s, errors) = let
    val b = ot_fixture_words(s)
    val r = run(b, (buf_len(b) - 8) / 2, errors)
    val () = buf_free(b)
in
    r
end

implement ligation_test_applied(run, b, m, flags, errors) = let
    val t = ligation_test_parse(b)
    val+ ~GlyphPassResult(result, status, visited, matches) = glyph_pass_ligature_t(
        b,
        t,
        m,
        run,
        ligation_test_flags(flags),
        0,
        @{kind = GlyphAll(), mask = 0u}
    )
    val () =
        case+ status of
        | GlyphPassApplied() => ()
        | GlyphPassDomain() => errors := (errors + (1))
        | GlyphPassReference() => errors := (errors + (1))
        | GlyphPassCapacity() => errors := (errors + (1))
        | GlyphPassContextSet() => errors := (errors + (1))
        | GlyphPassContextRule() => errors := (errors + (1))
        | GlyphPassContextAction() => errors := (errors + (1))
        | GlyphPassSequence() => errors := (errors + (1))
        | GlyphPassLigatureTable() => errors := (errors + (1))
        | GlyphPassLigatureOffset() => errors := (errors + (1))
        | GlyphPassLigatureRule() => errors := (errors + (1))
    val () = gsub_ligatures_dispose(t)
in
    result
end
