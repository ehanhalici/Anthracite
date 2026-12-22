#include "font/glyph/substitution/glyph_substitution_engine_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "data_font/glyph/substitution/glyph_substitution_stack_types.sats"
staload "data_font/glyph/substitution/glyph_substitution_engine_types.sats"

fun child(index: int, count: int): Buf =
    if ieq((index + 1), count) then
        ot_fixture_words("0001 0000 0001 0008 0001 0006 000A 0001 0001 0005")
    else let
        val b = ot_fixture_words("0005 0000 0001 0008 0003 0001 0001 000C 0000 0000 0001 0001 0005")
        val () = ot_fixture_put16(b, 18, (index + 1))
    in
        b
    end

fun append{n:nat} .<n>. (left: int(n), b: &Buf >> Buf, index: int, count: int): void =
    if left = 0 then
        ()
    else let
        val payload = child(index, count)
        val offset = ((buf_len(b) - 8) - 14)
        val () = ot_fixture_put16(b, (16 + (index * 2)), offset)
        val () = ot_fixture_append_tail(b, payload)
        val () = buf_free(payload)
    in
        append(left - 1, b, (index + 1), count)
    end

fun fixture{c:nat}(count: int(c)): Buf = let
    var b: Buf = ot_fixture_words("0001 0000 000A 000C 000E 0000 0000 0000")
    val () = ot_fixture_put16(b, 14, count)
    val () = buf_extend(b, 24 + 2 * count)
    val () = append(count, b, 0, count)
in
    b
end

(* The capacity divides its byte budgets by GLYPH_SUBSTITUTION_COLUMN_BYTES (the three columns of a
   glyph row) and GLYPH_SUBSTITUTION_FRAME_BYTES, constants: they are the sizes, so a change of a
   layout breaks this and the constant is updated. *)
fun layout(): Nat =
    if sizeof<GlyphCore> +sizeof<GlyphLinks> +sizeof<GlyphPosition>
        = i2sz(GLYPH_SUBSTITUTION_COLUMN_BYTES)
        andalso sizeof<GlyphSubstitutionFrame> = i2sz(GLYPH_SUBSTITUTION_FRAME_BYTES)
    then
        0
    else
        1

implement substitution_engine_stress() = let
    var errors: Nat = 0
    val mb = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(mb)
    val b = fixture(2048)
    val g = substitution_engine_parse(b)
    val run = substitution_engine_take(
        substitution_test_lookup(
            b,
            g,
            m,
            ligation_test_run("0005", errors),
            0,
            @{kind = GlyphAll(), mask = 0u}
        ),
        1,
        errors
    )
    val a = glyph_run_query(run, 0)
    val ok =
        ieq(a.core.glyph, 15) andalso ieq(a.core.sourceStart, 0) andalso ieq(a.core.sourceEnd, 2)
    val () = glyph_run_dispose(run)
    and () = ot_substitution_graph_dispose(g)
    and () = buf_free(b)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(mb)
in
    (errors + test_miss(ok) + layout())
end
