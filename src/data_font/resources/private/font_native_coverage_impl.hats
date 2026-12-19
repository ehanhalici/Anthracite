staload "data_font/native/text/native_text_coverage.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_items_types.sats"

(* Ownership-only adapter; Unicode/cmap traversal belongs to coverage.dats. *)
fun covered_file{n:nat}(
    dir: !SfntCharMap,
    b: !Buf,
    info: SfntMetadata,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(n),
    item: NativeTextItem
):<1> bool =
    if not(info.present) then
        false
    else let
        val+ NativeTextAssets(aux, words, lines, east) = assets
        val+ NativeTextAux(base, scripts, bidi, brackets, mirrors) = aux
        val+ NativeTextBase(data, norm, mcm) = base
        val+ NativeShapeData(db, category, ignorable, joining) = data
        val+ NativeTextAnalysis(text, doc, items, breaks, graphemes, source_length) = a
        val () = buf_index_borrow(b)
        val result = native_text_range_covered_in(
            dir,
            b,
            info.info,
            ignorable,
            text,
            item.start,
            item.finish
        )
        val () = buf_unindex_borrow(b)
    in
        result
    end

fun covered_fallback{n:nat}(
    dir: !SfntCharMap,
    b: &Option_vt(Buf) >> _,
    info: SfntMetadata,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(n),
    item: NativeTextItem
):<1> bool =
    case+ b of
    | @None_vt() => let
            prval () = fold@(b)
        in
            false
        end
    | @Some_vt(file) => let
            val result = covered_file(dir, file, info, assets, a, item)
            prval () = fold@(b)
        in
            result
        end

fun covered_in{n:nat}(
    f: !Font,
    assets: !NativeTextAssets,
    a: !NativeTextAnalysisOf(n),
    item: NativeTextItem,
    face: FontGlyphFace
):<1> bool =
    case+ f of
    | @FONT(s) => let
            val result =
                case+ face of
                | GlyphPrimaryFace() => covered_file(s.dir, s.file, s.info, assets, a, item)
                | GlyphFallbackFace() =>
                    covered_fallback(s.fb_dir, s.fb_file, s.fb_info, assets, a, item)
                | GlyphSymbolFace() =>
                    covered_fallback(s.sy_dir, s.sy_file, s.sy_info, assets, a, item)
                | GlyphEmojiFace() =>
                    covered_fallback(s.em_dir, s.em_file, s.em_info, assets, a, item)
            prval () = fold@(f)
        in
            result
        end

implement font_native_item_covered(f, assets, a, item, face) = covered_in(f, assets, a, item, face)
