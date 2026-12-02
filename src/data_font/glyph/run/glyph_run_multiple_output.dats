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

(* The glyph id of the step with left ids still to check is entry k - left of the table. *)
fun valid{c,k,r:nat | 4 * k <= c; r <= k} .<r>. (
    left: int(r),
    meta: &GlyphRunMeta,
    output: !BufN(c),
    count: int(k)
): bool =
    if left = 0 then
        true
    else if not(glyph_run_glyph(meta, bufn_get32(output, count - left))) then
        false
    else
        valid(left - 1, meta, output, count)

implement glyph_run_outputs(meta, output, count) = valid(count, meta, output, count)

(* The new nodes are rows u .. u+k-2 of the n; the row of the step with remaining nodes still to place is
   u + (k - 1 - remaining), a sum written as n - ((n - u) - slot) because u + k - 1 <= n bounds it. *)
fun insert{n,c,k,r,u:nat | 4 * k <= c; r + 1 <= k; u + k - 1 <= n} .<r>. (
    remaining: int(r),
    s: !GlyphStorage(n),
    total: int(n),
    core: &GlyphCore,
    start: int(u),
    previous: GlyphLink(n),
    next: GlyphLink(n),
    output: !BufN(c),
    count: int(k)
): GlyphLink(n) =
    if remaining = 0 then
        previous
    else let
        val index = count - remaining
        val node = total - ((total - start) - (index - 1))
        var nc: GlyphCore = glyph_run_multiple_core(core, bufn_get32(output, index), index, count)
        val () = glyph_run_initial(s, node, nc, previous, next)
        val () = glyph_run_next(s, previous, node)
    in
        insert(remaining - 1, s, total, core, start, node, next, output, count)
    end

implement glyph_run_insert(s, core, start, node, next, output, count) =
    insert(count - 1, s, glyph_storage_count(s), core, start, node, next, output, count)
