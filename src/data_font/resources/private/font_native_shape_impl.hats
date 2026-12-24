(* The lookups a cache leaves out are reported once, by the call that parsed it. *)
fn inert_reported(f: !Font, inert: Nat):<!wrt> void =
    if inert > 0 then
        font_report(f, ReportInertLookups(inert))
    else
        ()

(* The broken tables a cache was made without are reported once, by the call that parsed it, the
   last one read first. *)
fun dropped_reported{n:nat} .<n>. (f: !Font, xs: DroppedTables(n)):<!wrt> void =
    case+ xs of
    | ~DroppedNone() => ()
    | ~DroppedTable(table, reason, older) => let
            val () = font_report(f, ReportFaceTableDropped(table, ot_reason_code(reason)))
        in
            dropped_reported(f, older)
        end

(* Record borrowing stays in Font's owner; all shaping lives elsewhere. *)
fn face_shaped(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysis,
    contexts: !NativeTextContexts,
    item: NativeTextItem,
    face: FontGlyphFace,
    font: FaceId,
    language: OtShapeLanguage,
    masks: OtShapeMasks,
    scale: NativeShapeScale,
    inert: &Nat >> Nat,
    dropped: &DroppedTables(0) >> DroppedTablesAny
):<1> FontNativeRead =
    case+ face of
    | GlyphPrimaryFace() => (
            case+ f of
            | @FONT(s) => let
                    val result = font_native_primary_shape(
                        s.native_primary,
                        s.dir,
                        s.file,
                        s.info,
                        assets,
                        a,
                        contexts,
                        item,
                        @{face = face, font = font, generation = s.native_generation},
                        language,
                        masks,
                        scale,
                        inert,
                        dropped
                    )
                    prval () = fold@(f)
                in
                    result
                end
        )
    | GlyphFallbackFace() => (
            case+ f of
            | @FONT(s) => let
                    val result = font_native_fallback_shape(
                        s.native_fallback,
                        s.fb_dir,
                        s.fb_file,
                        s.fb_info,
                        assets,
                        a,
                        contexts,
                        item,
                        @{face = face, font = font, generation = s.native_fb_generation},
                        language,
                        masks,
                        scale,
                        inert,
                        dropped
                    )
                    prval () = fold@(f)
                in
                    result
                end
        )
    | GlyphSymbolFace() => (
            case+ f of
            | @FONT(s) => let
                    val result = font_native_fallback_shape(
                        s.native_symbol,
                        s.sy_dir,
                        s.sy_file,
                        s.sy_info,
                        assets,
                        a,
                        contexts,
                        item,
                        @{face = face, font = font, generation = s.native_sy_generation},
                        language,
                        masks,
                        scale,
                        inert,
                        dropped
                    )
                    prval () = fold@(f)
                in
                    result
                end
        )
    | GlyphEmojiFace() =>
        case+ f of
        | @FONT(s) => let
                val result = font_native_fallback_shape(
                    s.native_emoji,
                    s.em_dir,
                    s.em_file,
                    s.em_info,
                    assets,
                    a,
                    contexts,
                    item,
                    @{face = face, font = font, generation = s.native_em_generation},
                    language,
                    masks,
                    scale,
                    inert,
                    dropped
                )
                prval () = fold@(f)
            in
                result
            end

implement font_shape_native_item(
    f,
    assets,
    a,
    contexts,
    item,
    face,
    font,
    language,
    masks,
    scale
) = let
    var inert: Nat = 0
    var dropped = DroppedNone()
    val result = face_shaped(
        f,
        assets,
        a,
        contexts,
        item,
        face,
        font,
        language,
        masks,
        scale,
        inert,
        dropped
    )
    val () = dropped_reported(f, dropped)
    val () = inert_reported(f, inert)
in
    result
end
