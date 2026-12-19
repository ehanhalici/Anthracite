#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"

implement glyph_storage_core(s, index) = let
    val+ GlyphStorage(count, core, links, positions) = s
in
    arrayptr_get_at<GlyphCore>(core, g1int2uint_int_size(index))
end

implement glyph_storage_links{n}(s, index) = let
    val+ GlyphStorage(count, core, links, positions) = s
in
    arrayptr_get_at<GlyphStoredLinks(n)>(links, g1int2uint_int_size(index))
end

implement glyph_storage_position(s, index) = let
    val+ GlyphStorage(count, core, links, positions) = s
in
    arrayptr_get_at<GlyphPosition>(positions, g1int2uint_int_size(index))
end

implement glyph_storage_set_core(s, index, v) = let
    val+ GlyphStorage(count, core, links, positions) = s
in
    arrayptr_set_at<GlyphCore>(core, g1int2uint_int_size(index), v)
end

implement glyph_storage_set_links{n}(s, index, v) = let
    val+ GlyphStorage(count, core, links, positions) = s
in
    arrayptr_set_at<GlyphStoredLinks(n)>(links, g1int2uint_int_size(index), v)
end

implement glyph_storage_set_position(s, index, v) = let
    val+ GlyphStorage(count, core, links, positions) = s
in
    arrayptr_set_at<GlyphPosition>(positions, g1int2uint_int_size(index), v)
end

implement glyph_storage_node(s, node) = let
    val+ GlyphStorage(count, core, links, positions) = s
    val k = airlock_int(node)
in
    if k < 0 then
        @{found = false, at = 0}
    else if k < count then
        @{found = true, at = k}
    else
        @{found = false, at = 0}
end

implement glyph_storage_link(s, id) = let
    val k = airlock_int(id)
in
    if k = ~1 then
        @{at = false, done = true, node = 0}
    else
        case+ glyph_storage_node(s, k) of
        | @{found = false, at = _} => @{at = false, done = false, node = 0}
        | @{found = true, at = at} => @{at = true, done = false, node = at}
end

(* The target is at least as large, so every stored link of the source is also a valid link of the target. *)
fn widen{n,m:nat | n <= m}(l: GlyphStoredLinks(n)):<> GlyphStoredLinks(m) =
    @{life = l.life, previous = l.previous, next = l.next}

(* The row of the step with remaining rows still to copy is n - remaining: the rows go in order and
   the index is a subtraction of naturals. *)
fun copy{n,m,r:nat | r <= n; n <= m} .<r>. (
    remaining: int(r),
    count: int(n),
    source: !GlyphStorage(n),
    target: !GlyphStorage(m)
):<!wrt> void =
    if remaining = 0 then
        ()
    else let
        val index = count - remaining
        val () = glyph_storage_set_core(target, index, glyph_storage_core(source, index))
        val () =
            glyph_storage_set_links(target, index, widen{n,m}(glyph_storage_links(source, index)))
        val () = glyph_storage_set_position(target, index, glyph_storage_position(source, index))
    in
        copy(remaining - 1, count, source, target)
    end

implement glyph_storage_copy{n,m}(source, target) = let
    val count = glyph_storage_count(source)
in
    copy(count, count, source, target)
end
