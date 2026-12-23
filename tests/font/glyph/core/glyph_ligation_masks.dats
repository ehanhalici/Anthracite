#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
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
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

#include "font/glyph/core/glyph_metadata_door.hats"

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

fun stamped{n:nat}(s: !GlyphStorage(n), at: GlyphNode(n)): void = let
    var core: GlyphCore = glyph_storage_core(s, at)
in
    glyph_storage_set_core(s, at, glyph_run_new_mask(core, 2u))
end

(* A node outside the run is a broken fixture: fail loudly. *)
fun masked(run: GlyphRun(1)): GlyphRun(1) = let
    val+ ~GlyphRun(p, meta, s) = run
    val () =
        case+ glyph_storage_node(s, 1) of
        | @{found = false, at = _} => anth_die_void()
        | @{found = true, at = at} => stamped(s, at)
in
    GlyphRun(p, meta, s)
end

fun masks(b: !Buf, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val t = ligation_test_parse(b)
    val run = masked(ligation_test_run("000A 000B 000B", errors))
    val+ ~GlyphPassResult(run, status, visited, matches) = glyph_pass_ligature_t(
        b,
        t,
        m,
        run,
        ligation_test_flags(0),
        0,
        @{kind = GlyphMasked(), mask = 1u}
    )
    val meta = glyph_run_meta(run)
    val ok = ieq(meta.live, 3) andalso ieq(matches, 0) andalso ieq(visited, 3)
    val () = gsub_ligatures_dispose(t)
    and () = glyph_run_dispose(run)
in
    (errors + test_miss(ok))
end

fun rejected(b: !Buf, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val t = ligation_test_parse(b)
    val+ ~GlyphPassResult(run, status, visited, matches) = glyph_pass_ligature_t(
        b,
        t,
        m,
        ligation_test_run("000A 000B", errors),
        ligation_test_flags(0),
        0,
        @{kind = GlyphAll(), mask = 0u}
    )
    val v = glyph_run_query(run, 0)
    and meta = glyph_run_meta(run)
    val reference =
        case+ status of
        | GlyphPassReference() => true
        | GlyphPassApplied() => false
        | GlyphPassDomain() => false
        | GlyphPassCapacity() => false
        | GlyphPassContextSet() => false
        | GlyphPassContextRule() => false
        | GlyphPassContextAction() => false
        | GlyphPassSequence() => false
        | GlyphPassLigatureTable() => false
        | GlyphPassLigatureOffset() => false
        | GlyphPassLigatureRule() => false
    val ok =
        reference
            andalso ieq(meta.live, 2)
            andalso ieq(v.core.glyph, 10)
            andalso ieq(visited, 0)
            andalso ieq(matches, 0)
    val () = gsub_ligatures_dispose(t)
    and () = glyph_run_dispose(run)
in
    (errors + test_miss(ok))
end

implement ligation_test_masks() = let
    val b = ligation_test_table(10, 11, 14)
    and bytes = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(bytes)
    val errors = masks(b, m)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(bytes)
    val missing = (
        case+ glyph_metadata_parse_t(
            b,
            @{kind = ChildMissing(), span = @{offset = 0, length = 0}},
            3,
            128
        ) of
        | ~GlyphMetadataAccepted(raw) => let
                (* A font without GDEF classes takes them from Unicode, as the application prepares it; a run
                   without Unicode properties is not ready for it. *)
                val m = glyph_metadata_unicode(raw)
                val errors = rejected(b, m)
                val () = glyph_metadata_dispose(m)
            in
                errors
            end
        | ~GlyphMetadataRejected(e) => 1
    ): Nat
    val () = buf_free(b)
in
    errors + missing
end
