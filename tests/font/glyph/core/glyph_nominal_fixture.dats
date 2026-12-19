#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/core/glyph_nominal.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/glyph/core/glyph_nominal_contracts.sats"

fun nominal_decode_failed(): ScalarText = anth_die_box()

fun nominal_run_failed(): GlyphRun(0) = anth_die_box()

fun copy{c,n,i:nat} .<n>. (left: int(n), source: string, b: !BufN(c), i: int(i)): void =
    if left = 0 then
        ()
    else if i < bufn_capacity(b) then let
        val () = bufn_set(b, i, c_str_byte(source, i))
    in
        copy(left - 1, source, b, i + 1)
    end else
        ()

implement nominal_test_bytes(source) = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val length =
        (let
            val k = strlen_of(source)
        in
            if strlen_fits(k) then k else 0
        end): Sz
    val bn = bufn_make(max(length, 1))
in
    let
        val () = copy(length, source, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, length)
    in
        b
    end
end

implement nominal_test_decode(b) =
    case+ text_decode(b, buf_len(b)) of
    | ~InvalidTextSpan() => nominal_decode_failed()
    | ~DecodedText(text) => text

implement nominal_test_run(face, db, text) =
    case+ glyph_nominal_read(face, db, text, 3, 2147483663u) of
    | ~GlyphRunRejected(status) => nominal_run_failed()
    | ~GlyphRunCreated(run) => run
