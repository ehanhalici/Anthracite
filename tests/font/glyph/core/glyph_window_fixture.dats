#include "font/glyph/core/glyph_window_test.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"

fun glyph_window_gather_t_bound{n:nat}{nb:nat}(
    b: !BufN(nb),
    m: !GlyphMetadata,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    options: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
): GlyphWindowSpan = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = m
    var meta2: GlyphRunMeta = meta
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_window_gather(b, inner_, s, meta2, options, node, w, remaining)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_window_gather(b, h_, s, meta2, options, node, w, remaining)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_window_gather_t{n:nat}(
    b: !Buf,
    m: !GlyphMetadata,
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    options: GlyphWindowSelection,
    node: GlyphNode(n),
    w: !GlyphContextWindow,
    remaining: &WorkLeft >> WorkLeft
): GlyphWindowSpan = let
    val () = buf_index_borrow(b)
    val r = glyph_window_gather_t_bound(b, m, s, meta, options, node, w, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

fun window_test_failed(): GlyphContextWindow = anth_die_box()

implement window_test_make(limits) =
    case+ glyph_window_make(limits) of
    | ~WindowAllocated(w) => w
    | ~WindowRejected(status) => window_test_failed()

implement window_test_gather(b, m, run, o, node, w, remaining) = let
    val+ GlyphRun(phase, meta, storage) = run
in
    case+ glyph_storage_node(storage, airlock_int(node)) of
    | @{found = false, at = _} => @{status = WindowReference(), start = 0, count = 0, input = 0}
    | @{found = true, at = at} => glyph_window_gather_t(b, m, storage, meta, o, at, w, remaining)
end
