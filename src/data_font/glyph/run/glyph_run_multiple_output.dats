#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

(* A word of the glyph-ID table read as a glyph of the run: 0 <= w < meta.glyphs (at most 65535), or ~1 when the
   word is no glyph of the run. The proof of the glyph is the very comparison that accepts the word. *)
typedef GlyphWord = [g:int | ~1 <= g; g <= 65535] int(g)

fn word{c,i:nat | 4 * i + 4 <= c}(
    meta: &GlyphRunMeta,
    output: !BufN(c),
    index: int(i)
):<> GlyphWord = let
    val w = bufn_get32(output, index)
    val limit = meta.glyphs
in
    if w < 0 then ~1 else if w >= limit then ~1 else w
end

(* The new nodes are rows u .. u+k-2 of the n; the row of the step with remaining nodes still to place is
   u + (k - 1 - remaining), a sum written as n - ((n - u) - slot) because u + k - 1 <= n bounds it. Each row is
   written as its word is accepted and stays unreachable (beyond meta.used) until the whole table is accepted;
   a rejected word ends the walk without any change to a node of the run. *)
fun rest{n,c,k,r,u:nat | 4 * k <= c; k <= GLYPH_RUN_OUTPUT_MAX; r + 1 <= k; u + k - 1 <= n} .<r>. (
    remaining: int(r),
    s: !GlyphStorage(n),
    total: int(n),
    meta: &GlyphRunMeta,
    core: &GlyphCore,
    start: int(u),
    previous: GlyphLink(n),
    next: GlyphLink(n),
    output: !BufN(c),
    count: int(k)
):<1> @(bool, GlyphLink(n)) =
    if remaining = 0 then
        @(true, previous)
    else let
        val index = count - remaining
        val node = total - ((total - start) - (index - 1))
        val w = word(meta, output, index)
    in
        if w >= 0 then let
            var nc: GlyphCore = glyph_run_multiple_core(core, w, index, count)
            val () = glyph_run_initial(s, node, nc, previous, next)
            val () = glyph_run_next(s, previous, node)
        in
            rest(remaining - 1, s, total, meta, core, start, node, next, output, count)
        end else
            @(false, previous)
    end

(* The first new node is row u; it is linked after the node only once every word is accepted. *)
fn first{n,c,k,u:nat | 4 * k <= c; 2 <= k; k <= GLYPH_RUN_OUTPUT_MAX; u + k - 1 <= n}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    core: &GlyphCore,
    start: int(u),
    node: GlyphNode(n),
    next: GlyphLink(n),
    output: !BufN(c),
    count: int(k)
):<1> @(bool, GlyphLink(n)) = let
    val w = word(meta, output, 1)
in
    if w >= 0 then let
        var nc: GlyphCore = glyph_run_multiple_core(core, w, 1, count)
        val () = glyph_run_initial(s, start, nc, node, next)
    in
        rest(count - 2, s, glyph_storage_count(s), meta, core, start, start, next, output, count)
    end else
        @(false, node)
end

fn place{n,c,k,u:nat | 4 * k <= c; 1 <= k; k <= GLYPH_RUN_OUTPUT_MAX; u + k - 1 <= n}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    core: &GlyphCore,
    start: int(u),
    node: GlyphNode(n),
    next: GlyphLink(n),
    output: !BufN(c),
    count: int(k),
    head: natLte(65535)
):<1> @(bool, GlyphLink(n)) =
    if count = 1 then let
        val () = glyph_storage_set_core(s, node, glyph_run_multiple_core(core, head, 0, count))
    in
        @(true, node)
    end else let
        val done = first(s, meta, core, start, node, next, output, count)
    in
        if done.0 then let
            val () = glyph_run_next(s, node, start)
            val () = glyph_storage_set_core(s, node, glyph_run_multiple_core(core, head, 0, count))
        in
            done
        end else
            done
    end

implement glyph_run_insert(s, meta, core, start, node, next, output, count) = let
    val w = word(meta, output, 0)
in
    if w >= 0 then
        place(s, meta, core, start, node, next, output, count, w)
    else
        @(false, node)
end
