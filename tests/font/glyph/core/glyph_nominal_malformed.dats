#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/core/glyph_nominal.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/core/glyph_nominal_contracts.sats"

fun fixture(): Buf = let
    val b = bufn_make(7)
    val () = bufn_set(b, 0, 224)
    and () = bufn_set(b, 1, 128)
    and () = bufn_set(b, 2, 65)
    val () = bufn_set(b, 3, 192)
    and () = bufn_set(b, 4, 175)
    and () = bufn_set(b, 5, 0)
    and () = bufn_set(b, 6, 255)
    var b = buf_index_close(b)
    val () = buf_extend(b, 7)
in
    b
end

fun rows{n:nat} .<n>. (
    left: int(n),
    face: !SfntFace,
    run: !GlyphRun(0),
    i: GlyphLinkId,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val v = glyph_run_query(run, i)
        val cp =
            if ieq(i, 2) then
                65
            else if ieq(i, 5) then
                0
            else
                UNICODE_REPLACEMENT_SCALAR
        val ok =
            ieq(v.core.scalar, cp)
                andalso ieq(v.core.glyph, sfnt_glyph(face, cp))
                andalso ieq(v.core.sourceStart, i)
                andalso ieq(v.core.sourceEnd, (i + 1))
                andalso ieq(v.core.cluster, i)
    in
        rows(left - 1, face, run, (i + 1), (acc + test_miss(ok)))
    end

implement nominal_test_malformed(face, db) = let
    val b = fixture()
    val text = nominal_test_decode(b)
    val run = nominal_test_run(face, db, text)
    val errors = rows(7, face, run, 0, 0)
    val ok = ieq(scalar_count(text), 7) andalso ieq(scalar_errors(text), 5)
    val () = glyph_run_dispose(run)
    and () = scalar_dispose(text)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end
