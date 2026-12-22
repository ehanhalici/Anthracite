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

fun bytes{c,n,i:nat | 2 * (n + i) <= c} .<n>. (left: int(n), b: !BufN(c), i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(b, 2 * i, if ieq(i % 2, 0) then 216 else 217)
        val () = bufn_set(b, 2 * i + 1, if ieq(i % 2, 0) then 168 else 142)
    in
        bytes(left - 1, b, i + 1)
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
        val cp = if ieq(i % 2, 0) then 1576 else 1614
        val ok =
            ieq(v.core.scalar, cp)
                andalso ieq(v.core.glyph, sfnt_glyph(face, cp))
                andalso ieq(v.core.sourceStart, i * 2)
                andalso ieq(v.core.sourceEnd, (i + 1) * 2)
                andalso ieq(v.core.cluster, (i / 2) * 4)
                andalso g0uint_eq_uint(v.core.mask, 2147483663u)
    in
        rows(left - 1, face, run, (i + 1), (acc + test_miss(ok)))
    end

implement nominal_test_stress(face, db) = let
    val bn = bufn_make(WORD16_MODULUS)
    val () = bytes(WORD16_SIGN_BIT, bn, 0)
    var b = buf_index_close(bn)
    val () = buf_extend(b, WORD16_MODULUS)
    val text = nominal_test_decode(b)
    val run = nominal_test_run(face, db, text)
    val errors = rows(WORD16_SIGN_BIT, face, run, 0, 0)
    val meta = glyph_run_meta(run)
    val ok =
        ieq(meta.live, WORD16_SIGN_BIT)
            andalso ieq(meta.used, WORD16_SIGN_BIT)
            andalso ieq(meta.sourceLength, WORD16_MODULUS)
    val () = glyph_run_dispose(run)
    and () = scalar_dispose(text)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end
