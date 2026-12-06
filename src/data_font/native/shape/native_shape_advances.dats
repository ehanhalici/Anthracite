#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/opentype/definition/gdef_types.sats"

(* A run list that does not end at -1 within meta.live hops, or names a node outside the run, is reported as false. *)
fun mark(kind: GdefGlyphKind): bool =
    case+ kind of
    | GlyphMark() => true
    | GlyphBase() => false
    | GlyphLigature() => false
    | GlyphComponent() => false
    | GlyphUnclassified() => false

fun cleared(m: !GlyphMetadata, core: &GlyphCore, p: GlyphPosition): GlyphPosition = let
    val property = glyph_metadata_core_property(m, core)
in
    if core.ignorable then
        @{
            xAdvance = 0,
            yAdvance = 0,
            xOffset = 0,
            yOffset = p.yOffset,
            attachment = p.attachment,
            parent = p.parent,
            anchorX = p.anchorX,
            anchorY = p.anchorY
        }
    else if mark(property.property.kind) then
        @{
            xAdvance = 0,
            yAdvance = 0,
            xOffset = p.xOffset,
            yOffset = p.yOffset,
            attachment = p.attachment,
            parent = p.parent,
            anchorX = p.anchorX,
            anchorY = p.anchorY
        }
    else
        p
end

fun walk{n,k:nat} .<k>. (
    left: int(k),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    m: !GlyphMetadata,
    node: GlyphLink(n)
): bool =
    if left = 0 then
        node < 0
    else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => false
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val p = glyph_storage_position(s, at)
                and links = glyph_storage_links(s, at)
                val () = glyph_storage_set_position(s, at, cleared(m, core, p))
            in
                walk(left - 1, s, meta, m, links.next)
            end

fun walk_live{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    m: !GlyphMetadata,
    node: GlyphLink(n)
): bool = let
    val live = meta.live
in
    walk(live, s, meta, m, node)
end

fun started{n:nat}(s: !GlyphStorage(n), meta: &GlyphRunMeta, m: !GlyphMetadata): bool =
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} => walk_live(s, meta, m, ~1)
    | @{at = true, done = _, node = first} => walk_live(s, meta, m, first)
    | @{at = false, done = false, node = _} => false

implement native_shape_clear_advances(cache, p) = let
    val+ NativeShapeCache(m, sub, pos, face, plans) = cache
    var q: GlyphPositioned(0) = p
    val+ @PositionAccumulating(run, scale) = q
    val+ @GlyphRun(phase, meta, s) = run
    val ok = started(s, meta, m)
    prval () = fold@(run)
    prval () = fold@(q)
    val r = q
in
    if ok then
        NativeShapeClearDone(r)
    else
        NativeShapeClearBroken(r)
end
