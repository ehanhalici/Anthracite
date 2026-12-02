#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/substitution/gsub_sequences.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_expansion_types.sats"
staload "data_font/glyph/core/glyph_expansion_work.sats"

(* Inserts the fresh nodes that follow at. The node of a step is the storage count minus room (its slot is
   n - room), so no node id is ever added up; the sequence fits while it needs no more than room - i + 1
   slots (k <= room + i). *)
fun insert{nb:nat}{n,k,r,i,m:nat | i + r <= k; k <= 65535; k <= m + i; m <= n; 1 <= i} .<r>. (
    left: int(r),
    size: int(n),
    s: !GlyphStorage(n),
    core: &GlyphCore,
    previous: GlyphLink(n),
    next: GlyphLink(n),
    b: !BufN(nb),
    view: GsubSequenceViewOf(k),
    index: int(i),
    room: int(m)
): GlyphLink(n) =
    if left = 0 then
        previous
    else let
        val node = size - room
        var nc: GlyphCore =
            glyph_run_multiple_core(core, gsub_sequence_glyph_n(b, view, index), index, view.count)
        val () = glyph_run_initial(s, node, nc, previous, next)
        val () = glyph_run_next(s, previous, node)
    in
        insert(left - 1, size, s, core, node, next, b, view, index + 1, room - 1)
    end

fun apply{nb:nat}{n,u,k:nat | u + k - 1 <= n; 1 <= k; k <= 65535}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    at: GlyphNode(n),
    node: int,
    b: !BufN(nb),
    view: GsubSequenceViewOf(k),
    used: int(u),
    count: int(k)
): GlyphMetaOutcome = let
    var core: GlyphCore = glyph_storage_core(s, at)
    val links = glyph_storage_links(s, at)
    val size = glyph_storage_count(s)
    val last = insert(count - 1, size, s, core, at, links.next, b, view, 1, size - used)
    val () = glyph_run_previous(s, links.next, last)
    val () = glyph_storage_set_core(
        s,
        at,
        glyph_run_multiple_core(core, gsub_sequence_glyph_n(b, view, 0), 0, view.count)
    )
in
    MetaUpdated(glyph_run_expansion_meta(meta, node, last, count - 1))
end

(* The sequence fits when used + count - 1 <= the storage count, compared as count - 1 <= n - used. *)
fun fitted{nb:nat}{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    at: GlyphNode(n),
    node: int,
    b: !BufN(nb),
    view: GsubSequenceView
): GlyphMetaOutcome = let
    val v = view
    and used = meta.used
    val count = v.count
in
    if count < 1 then
        MetaRejected()
    else if count - 1 > glyph_storage_count(s) - used then
        MetaRejected()
    else
        apply(s, meta, at, node, b, v, used, count)
end

implement glyph_expansion_replace(s, meta0, node, b, view) = let
    var meta: GlyphRunMeta = meta0
in
    case+ glyph_storage_node(s, node) of
    | @{found = false, at = _} => MetaRejected()
    | @{found = true, at = at} => fitted(s, meta, at, node, b, view)
end
