#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/cstr.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/core/glyph_nominal.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/core/glyph_nominal_contracts.sats"
staload "data_text/source/text_source.sats"
#include "./../../../support/test_scalar_text.hats"

fun rows{n:nat} .<n>. (
    left: int(n),
    run: !GlyphRun(0),
    text: !ScalarText,
    i: GlyphLinkId,
    missing: &int >> _,
    clusters: &int >> _,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val v = glyph_run_query(run, i)
        val () =
            if ieq(v.core.glyph, 0) then
                missing := missing + 1
            else
                ()
        val () =
            if ieq(v.core.cluster, v.core.sourceStart) then
                clusters := clusters + 1
            else
                ()
        val ok =
            scalar_value_is(text, i, v.core.scalar)
                andalso scalar_start_is(text, i, v.core.sourceStart)
                andalso scalar_end_is(text, i, v.core.sourceEnd)
                andalso g0uint_eq_uint(v.core.mask, 2147483663u)
    in
        rows(left - 1, run, text, (i + 1), missing, clusters, (acc + test_miss(ok)))
    end

fun rows_checked(
    count: int,
    run: !GlyphRun(0),
    text: !ScalarText,
    missing: &int >> int,
    clusters: &int >> int
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        rows(n, run, text, 0, missing, clusters, 0)
    else
        1
end

fun inspect(face: !SfntFace, db: !UnicodeDb, text: !ScalarText, length: int): Nat = let
    val run = nominal_test_run(face, db, text)
    val count = scalar_count(text)
    var missing: int = 0
    and clusters: int = 0
    val source_errors = rows_checked(count, run, text, missing, clusters)
    val malformed = scalar_errors(text)
    val meta = glyph_run_meta(run)
    val ok =
        ieq(meta.live, count) andalso ieq(meta.used, count) andalso ieq(meta.sourceLength, length)
    val () = println!(
        "event=glyph_nominal_note scalars=",
        count,
        " malformed=",
        malformed,
        " grapheme_clusters=",
        clusters,
        " nominal_notdef=",
        missing,
        " glyph_domain=",
        meta.glyphs,
        " source_errors=",
        source_errors
    )
    val () = glyph_run_dispose(run)
in
    ((source_errors + malformed) + test_miss(ok))
end

implement nominal_test_file(face, db, path) =
    case+ text_file_read(path) of
    | ~TextFileError(e) => let
            val () = println!("event=glyph_nominal_note io_status=failed")
        in
            1
        end
    | ~TextFile(b) => let
            val text = nominal_test_decode(b)
            val errors = inspect(face, db, text, buf_len(b))
            val () = scalar_dispose(text)
            and () = buf_free(b)
        in
            errors
        end
