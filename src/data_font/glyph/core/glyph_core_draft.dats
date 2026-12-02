#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/core/glyph_core_draft_types.sats"
staload "data_font/glyph/core/glyph_core_draft.sats"

(* The rows below left, from the last to the first: the index is left - 1, a subtraction of naturals. *)
fun copy{n,f:nat | f <= n} .<f>. (
    left: int(f),
    source: !arrayptr(GlyphCore, n),
    target: !arrayptr(GlyphCore, n)
): void =
    if left = 0 then
        ()
    else let
        val index = left - 1
        val value = arrayptr_get_at<GlyphCore>(source, i2sz(index))
        val () = arrayptr_set_at<GlyphCore>(target, i2sz(index), value)
    in
        copy(index, source, target)
    end

(* Rows past the live prefix are empty already: the copy covers the live prefix clipped to the storage length. *)
fun clipped{n:nat}(used: Nat, n: int(n)): [f:nat | f <= n] int(f) = if used <= n then used else n

implement glyph_core_draft_make(source, used) = let
    val+ ~GlyphStorage(n, core, links, positions) = source
    val scratch = mem_array_make_elt<GlyphCore>(i2sz(n), glyph_core_empty())
    val () = copy(clipped(used, n), core, scratch)
in
    GlyphCoreDraft(core, GlyphStorage(n, scratch, links, positions))
end

implement glyph_core_draft_commit(draft) = let
    val+ ~GlyphCoreDraft(old, scratch) = draft
    val () = mem_array_free(old, i2sz(glyph_storage_count(scratch)))
in
    scratch
end

implement glyph_core_draft_rollback(draft) = let
    val+ ~GlyphCoreDraft(old, scratch) = draft
    val+ ~GlyphStorage(n, core, links, positions) = scratch
    val () = mem_array_free(core, i2sz(n))
in
    GlyphStorage(n, old, links, positions)
end
