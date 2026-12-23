#include "mem_array.hats"

(* The glyph column a ligature query takes, read once from the first k words of a test's table: a
   word that is no uint16 glyph id is a broken fixture and stops the test. *)
fun ot_query_glyphs_fill{l:addr}{c,k,i:nat | i <= k; 4 * k <= c; k <= SZ_MAX} .<k-i>. (
    words: !BufN(c),
    glyphs: !arrayptr(natLte(65535), l, k),
    k: int(k),
    i: int(i)
): void =
    if i < k then let
        val w = bufn_get32(words, i)
        val () =
            if w < 0 then
                anth_die_void()
            else if w > 65535 then
                anth_die_void()
            else
                arrayptr_set_at<natLte(65535)>(glyphs, i2sz(i), w)
    in
        ot_query_glyphs_fill(words, glyphs, k, i + 1)
    end else
        ()

fun ot_query_glyphs{c,k:nat | 4 * k <= c; k <= SZ_MAX}(
    words: !BufN(c),
    k: int(k)
): [l:addr] arrayptr(natLte(65535), l, k) = let
    val glyphs = mem_array_make_elt<natLte(65535)>(i2sz(k), 0)
    val () = ot_query_glyphs_fill(words, glyphs, k, 0)
in
    glyphs
end
