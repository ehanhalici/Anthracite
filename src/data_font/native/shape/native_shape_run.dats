#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fn substitutions{nb,m,k:nat | k <= m; m <= nb}(
    b: !BufN(nb),
    info: SfntInfo,
    md: !GlyphMetadataOf(k),
    sub: &NativeSubstitutionOf(m) >> NativeSubstitutionOf(m),
    pos: !NativePositioningOf(m),
    plan: !NativeShapePlan,
    run: GlyphRun(1),
    scale: NativeShapeScale
):<1> NativeShapeRead = let
    val+ ~SubStageResult(run, status, applied, matches) =
        native_shape_substitute(b, md, sub, plan, run)
    val ready =
        case+ status of
        | GlyphPassApplied() => true
        | GlyphPassDomain() => false
        | GlyphPassReference() => false
        | GlyphPassCapacity() => false
in
    if ready then
        native_shape_positioned(b, info, md, pos, plan, run, scale)
    else let
        val () = glyph_run_dispose(run)
        var e: NativeShapeError = native_shape_error(NativeShapeSubstitution())
        val () = e.substitution := status
    in
        NativeShapeRejected(e)
    end
end

fn nominal{nb,m,k:nat | k <= m; m <= nb}(
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    md: !GlyphMetadataOf(k),
    sub: &NativeSubstitutionOf(m) >> NativeSubstitutionOf(m),
    pos: !NativePositioningOf(m),
    plan: !NativeShapePlan,
    data: !NativeShapeData,
    text: !ScalarText,
    context: ArabicContext,
    scale: NativeShapeScale
):<1> NativeShapeRead = let
    val+ NativeShapeData(db, category, ignored, joining) = data
    val+ NativeShapePlan(selected, positions, p) = plan
in
    case+ glyph_nominal_read_bytes(dir, b, info, db, text, p.face.font, 0u) of
    | ~GlyphRunRejected(status) => let
            var e: NativeShapeError = native_shape_error(NativeShapeNominal())
            val () = e.edit := status
        in
            NativeShapeRejected(e)
        end
    | ~GlyphRunCreated(run) => substitutions(
            b,
            info,
            md,
            sub,
            pos,
            plan,
            native_shape_prepare(data, plan, context, run),
            scale
        )
end

(* The cache was parsed from the first m bytes of its image: shaping reads it with an image of nb bytes only
   when m <= nb. The one comparison of a shaping call, after which every metadata, lookup and context program
   of the cache is a proven read. *)
fn cache_fits{nb,m:nat}(b: !BufN(nb), m: int(m)):<> bool(m <= nb) = m <= bufn_capacity(b)

implement native_shape_image_refused() =
    println!("event=native_shape status=rejected reason=image_shorter_than_cache")

fn cache_refused():<1> NativeShapeRead = let
    val () = native_shape_image_refused()
in
    NativeShapeRejected(native_shape_error(NativeShapeFace()))
end

fn cached{nb,m:nat}(
    dir: !SfntCharMap,
    b: !BufN(nb),
    info: SfntInfo,
    meta: !NativeShapeMetadata(m),
    sub: &NativeSubstitutionOf(m) >> NativeSubstitutionOf(m),
    pos: !NativePositioningOf(m),
    plan: !NativeShapePlan,
    data: !NativeShapeData,
    text: !ScalarText,
    context: ArabicContext,
    scale: NativeShapeScale
):<1> NativeShapeRead = let
    val+ NativeShapeMetadata(image, md) = meta
in
    if cache_fits(b, image) then
        nominal(dir, b, info, md, sub, pos, plan, data, text, context, scale)
    else
        cache_refused()
end

implement native_shape_run(dir, b, info, cache, plan, data, text, context, scale) = let
    val+ @NativeShapeCache(meta, sub, pos, face, plans) = cache
    val+ NativeShapePlan(selected, positions, p) = plan
    val+ NativeShapeText(source, profile) = text
    val valid =
        ieq(face.font, p.face.font)
            andalso ieq(face.glyphs, p.face.glyphs)
            andalso ieq(face.units, p.face.units)
            andalso ieq(info.glyphs, face.glyphs)
            andalso ieq(info.units, face.units)
            andalso native_shape_profile_equal(profile, p.request.profile)
in
    if valid then let
        val r = cached(dir, b, info, meta, sub, pos, plan, data, source, context, scale)
        prval () = fold@(cache)
    in
        r
    end else let
        prval () = fold@(cache)
    in
        NativeShapeRejected(native_shape_error(NativeShapeFace()))
    end
end
