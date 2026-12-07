#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/grapheme/grapheme.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_nominal_work.sats"

fun following{n,c,k,i:nat | i + k <= n; i + k <= c; 4 * c <= SZ_MAX; 1 <= k}(
    left: int(k),
    index: int(i)
): GlyphLink(n) = if left = 1 then ~1 else index + 1

fun fill{nb:nat}{im:nat | im <= nb}{c,n,k,i:nat | i + k <= n; i + k <= c; 4 * c <= SZ_MAX} .<k>. (
    left: int(k),
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfoOf(im),
    db: !UnicodeDb,
    text: !ScalarTextOf(c),
    s: !GlyphStorage(n),
    mask: uint,
    state: GraphemeState,
    cluster: Nat,
    index: int(i)
): void =
    if left = 0 then
        ()
    else let
        val cp = scalar_value_at(text, index)
        and start = scalar_start_at(text, index)
        val step = grapheme_step(db, state, cp)
        val current = if step.boundary then start else cluster
        val seed: GlyphSeed = @{
            glyph = sfnt_map_direct(dir, cp),
            scalar = cp,
            sourceStart = start,
            sourceEnd = scalar_end_at(text, index),
            cluster = current,
            mask = mask
        }
        var sc: GlyphCore = glyph_run_seed_core(seed)
        val () = glyph_run_initial(s, index, sc, index - 1, following{n,c,k,i}(left, index))
    in
        fill(left - 1, dir, b, info, db, text, s, mask, step.state, current, index + 1)
    end

implement glyph_nominal_fill(face, db, text, s, mask, count) = let
    val+ SfntFace(b, info, _) = face
    val dir = sfnt_charmap_make()
    val () = sfnt_direct_fill_buf(dir, b, info)
    val () = buf_index_borrow(b)
    val r = glyph_nominal_fill_bytes(dir, b, info, db, text, s, mask, count)
    val () = buf_unindex_borrow(b)
    val () = sfnt_charmap_free(dir)
in
    r
end

(* False when count rows do not fit the storage; nothing is written then. *)
implement glyph_nominal_fill_bytes(dir, b, info, db, text, s, mask, count) = let
    val rows = count
in
    if rows <= glyph_storage_count(s) then (
        if rows <= scalar_count(text) then let
            val bound = sfnt_info_bind(info, bufn_len(b))
            val () = fill(rows, dir, b, bound, db, text, s, mask, grapheme_initial(), 0, 0)
        in
            true
        end else
            false
    ) else
        false
end
