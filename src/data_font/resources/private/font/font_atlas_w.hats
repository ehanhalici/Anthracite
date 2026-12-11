implement font_atlas_w(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.aw
        in
            fold@(f);
            value
        end

implement font_atlas_h(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.ah
        in
            fold@(f);
            value
        end

implement font_tex(f) =
    case+ f of
    | @FONT(s) => let
            val t = s.tex
        in
            fold@(f);
            t
        end

implement put_file(f, b) =
    case+ f of
    | @FONT(s) => let
            val () = font_native_cache_reset(s.native_primary)
            val () = s.native_generation := font_native_generation_next(s.native_generation)
            val old = s.file
            val () = s.file := b
            val () = fold@(f)
        in
            buf_free(old)
        end

(* The face bytes are read at offsets the type checker proves below n, the length of the
   image the offsets were proven in (a window or a CFF span of the installed face). The bytes
   are compared with n once per read; bytes of another length (a face swapped between the
   lookup and the read) are reported and read as 0, never read at a stray offset. *)
fun file_image_mismatch(): [v:nat | v < 256] int(v) = let
    val () =
        println!("event=font_file_read status=rejected reason=image_length_mismatch fallback=zero")
in
    0
end

fun file_image_mismatch16(): [v:nat | v <= 65535] int(v) = let
    val _ = file_image_mismatch()
in
    0
end

fun image_u8{c,n,p:nat | p < n}(b: !BufN(c), n: int(n), p: int(p)): [v:nat | v < 256] int(v) = let
    val len = bufn_len(b)
in
    if n = len then
        bufn_get(b, p)
    else
        file_image_mismatch()
end

fun image_u16{c,n,p:nat | p + 2 <= n; c <= SZ_MAX}(
    b: !BufN(c),
    n: int(n),
    p: int(p)
): [v:nat | v <= 65535] int(v) = let
    val len = bufn_len(b)
in
    if n = len then
        sfnt_u16_at(b, p)
    else
        file_image_mismatch16()
end

(* The signed 32-bit word of two big-endian halves; the high half is the two's complement
   one, so a half of 0x8000 or more is negative. *)
fun i32_of_halves{hi,lo:nat | hi <= 65535; lo <= 65535}(hi: int(hi), lo: int(lo)): I32 =
    if hi < 32768 then
        hi * 65536 + lo
    else
        (hi - 65536) * 65536 + lo

(* A mismatch reads both halves as 0, each reported like a 16-bit read. *)
fun image_i32{c,n,p:nat | p + 4 <= n; c <= SZ_MAX}(b: !BufN(c), n: int(n), p: int(p)): I32 = let
    val len = bufn_len(b)
in
    if n = len then
        i32_of_halves(sfnt_u16_at(b, p), sfnt_u16_at(b, p + 2))
    else let
        val hi = file_image_mismatch16()
        val lo = file_image_mismatch16()
    in
        i32_of_halves(hi, lo)
    end
end

implement file_u8_at(f, n, p) =
    case+ f of
    | @FONT(s) => let
            val () = buf_index_var(s.file)
            val v = image_u8(s.file, n, p)
            val () = buf_unindex_var(s.file)
        in
            fold@(f);
            v
        end

implement file_u16_at(f, n, p) =
    case+ f of
    | @FONT(s) => let
            val () = buf_index_var(s.file)
            val v = image_u16(s.file, n, p)
            val () = buf_unindex_var(s.file)
        in
            fold@(f);
            v
        end

implement file_i16_at(f, n, p) = let
    val v = file_u16_at(f, n, p)
in
    if v >= 32768 then v - 65536 else v
end

implement font_cff_i32_at(f, n, p) =
    case+ f of
    | @FONT(s) => let
            val () = buf_index_var(s.file)
            val v = image_i32(s.file, n, p)
            val () = buf_unindex_var(s.file)
        in
            fold@(f);
            v
        end

fun zero_atlas(b: !BufN(FONT_ATLAS_BYTES)): void = let
    val () = zero_words(b, 0, 262144)
in
    bufn_set_len(b, 0)
end

implement clear_atlas(f) =
    case+ f of
    | @FONT(s) => let
            val () = zero_atlas(s.atlas)
            val () = s.pen_x := 2
            val () = s.pen_y := 2
            val () = s.row_h := 0
        in
            fold@(f)
        end

(* A face is its bytes, its proven SfntInfo, its glyph locations and its CFF context; every
   count, offset and table of the face is read from them, so a swap moves the whole face at once. *)
implement install_face_tables(f, info, loca) =
    case+ f of
    | @FONT(s) => let
            val old = s.loca
            val () = s.loca := loca
            val () = sfnt_loca_free(old)
            val () = s.info := @{present = true, info = info}
            val bind = sfnt_direct_fill_bound(s.dir, s.file, info)
            val () =
                s.cff_ctx := (
                    case+ info.outline of
                    | OutlineTrueType() => sfnt_cff_context_empty()
                    | OutlineCff() => sfnt_cff_context(s.file, info)
                )
        in
            fold@(f);
            bind
        end

(* The face swaps with the fallback only when a fallback source is installed. *)
implement swap_fb(f) =
    case+ f of
    | @FONT(s) => let
            val fb = s.fb_file
        in
            case+ fb of
            | ~Some_vt(source) => let
                    val previous = s.file
                    val () = s.file := source
                    val () = s.fb_file := Some_vt(previous)
                    val ti = s.info;
                    val () = s.info := s.fb_info;
                    val () = s.fb_info := ti
                    val tc = s.cff_ctx;
                    val () = s.cff_ctx := s.fb_cff_ctx;
                    val () = s.fb_cff_ctx := tc
                    val td = s.dir;
                    val () = s.dir := s.fb_dir;
                    val () = s.fb_dir := td
                    val tl = s.loca;
                    val () = s.loca := s.fb_loca;
                    val () = s.fb_loca := tl
                in
                    fold@(f)
                end
            | ~None_vt() => let
                    val () = s.fb_file := None_vt()
                in
                    fold@(f)
                end
        end

(* The CFF context is built on the font blob, which then moves on to the Font. *)
fun cff_ctx_of(b: &Buf, info: SfntInfo): SfntCffContext =
    case+ info.outline of
    | OutlineTrueType() => sfnt_cff_context_empty()
    | OutlineCff() => sfnt_cff_context(b, info)

fun fallback_cff_ctx(b0: Buf, info: SfntInfo): @(SfntCffContext, Buf) = let
    var b = b0
    val ctx = cff_ctx_of(b, info)
in
    @(ctx, b)
end

implement install_fallback(f, b0, info, loca) = let
    val @(cff_ctx, b) = fallback_cff_ctx(b0, info)
in
    case+ f of
    | @FONT(s) => let
            val () = font_native_cache_reset(s.native_fallback)
            val () = s.native_fb_generation := font_native_generation_next(s.native_fb_generation)
            val bind = sfnt_direct_fill_bound(s.fb_dir, b, info)
            val old = s.fb_file;
            val () = s.fb_file := Some_vt(b)
            val old_loca = s.fb_loca;
            val () = s.fb_loca := loca
            val () = sfnt_loca_free(old_loca)
            val () = s.fb_info := @{present = true, info = info}
            val () = s.fb_cff_ctx := cff_ctx
            val () = s.fb_has := On
            val () = fold@(f)
            val () = release_fallback(old)
        in
            bind
        end
end

implement font_has_fb(f) =
    case+ f of
    | @FONT(s) => let
            val h = is_on(s.fb_has)
        in
            fold@(f);
            h
        end

implement swap_sy(f) =
    case+ f of
    | @FONT(s) => let
            val sy = s.sy_file
        in
            case+ sy of
            | ~Some_vt(source) => let
                    val previous = s.file
                    val () = s.file := source
                    val () = s.sy_file := Some_vt(previous)
                    val ti = s.info;
                    val () = s.info := s.sy_info;
                    val () = s.sy_info := ti
                    val tc = s.cff_ctx;
                    val () = s.cff_ctx := s.sy_cff_ctx;
                    val () = s.sy_cff_ctx := tc
                    val td = s.dir;
                    val () = s.dir := s.sy_dir;
                    val () = s.sy_dir := td
                    val tl = s.loca;
                    val () = s.loca := s.sy_loca;
                    val () = s.sy_loca := tl
                in
                    fold@(f)
                end
            | ~None_vt() => let
                    val () = s.sy_file := None_vt()
                in
                    fold@(f)
                end
        end

implement install_symbol(f, b0, info, loca) = let
    val @(cff_ctx, b) = fallback_cff_ctx(b0, info)
in
    case+ f of
    | @FONT(s) => let
            val () = font_native_cache_reset(s.native_symbol)
            val () = s.native_sy_generation := font_native_generation_next(s.native_sy_generation)
            val bind = sfnt_direct_fill_bound(s.sy_dir, b, info)
            val old = s.sy_file;
            val () = s.sy_file := Some_vt(b)
            val old_loca = s.sy_loca;
            val () = s.sy_loca := loca
            val () = sfnt_loca_free(old_loca)
            val () = s.sy_info := @{present = true, info = info}
            val () = s.sy_cff_ctx := cff_ctx
            val () = s.sy_has := On
            val () = fold@(f)
            val () = release_fallback(old)
        in
            bind
        end
end

implement font_has_sy(f) =
    case+ f of
    | @FONT(s) => let
            val h = is_on(s.sy_has)
        in
            fold@(f);
            h
        end

implement swap_em(f) =
    case+ f of
    | @FONT(s) => let
            val em = s.em_file
        in
            case+ em of
            | ~Some_vt(source) => let
                    val previous = s.file
                    val () = s.file := source
                    val () = s.em_file := Some_vt(previous)
                    val ti = s.info;
                    val () = s.info := s.em_info;
                    val () = s.em_info := ti
                    val tc = s.cff_ctx;
                    val () = s.cff_ctx := s.em_cff_ctx;
                    val () = s.em_cff_ctx := tc
                    val td = s.dir;
                    val () = s.dir := s.em_dir;
                    val () = s.em_dir := td
                    val tl = s.loca;
                    val () = s.loca := s.em_loca;
                    val () = s.em_loca := tl
                in
                    fold@(f)
                end
            | ~None_vt() => let
                    val () = s.em_file := None_vt()
                in
                    fold@(f)
                end
        end

implement install_emoji(f, b0, info, loca) = let
    (* The emoji face keeps its layout tables: its ccmp ligatures fold a skin tone modifier or a
       ZWJ sequence into one glyph. The lookup that deletes glyphs is kept inert
       (ot_multiple_lookup_parse_bound). *)
    val @(cff_ctx, b) = fallback_cff_ctx(b0, info)
in
    case+ f of
    | @FONT(s) => let
            val () = font_native_cache_reset(s.native_emoji)
            val () = s.native_em_generation := font_native_generation_next(s.native_em_generation)
            val bind = sfnt_direct_fill_bound(s.em_dir, b, info)
            val old = s.em_file;
            val () = s.em_file := Some_vt(b)
            val old_loca = s.em_loca;
            val () = s.em_loca := loca
            val () = sfnt_loca_free(old_loca)
            val () = s.em_info := @{present = true, info = info}
            val () = s.em_cff_ctx := cff_ctx
            val () = s.em_has := On
            val () = fold@(f)
            val () = release_fallback(old)
        in
            bind
        end
end

implement font_has_em(f) =
    case+ f of
    | @FONT(s) => let
            val h = is_on(s.em_has)
        in
            fold@(f);
            h
        end

(* The installed face's bytes and tables trade places with the held style face's. *)
fun face_exchange(
    file: &Buf >> _,
    info: &SfntMetadata >> _,
    loca: &SfntLoca >> _,
    cff_ctx: &SfntCffContext >> _,
    held: &Option_vt(StyleFace_) >> _
): void =
    case+ held of
    | @Some_vt(face) => let
            val () =
                case+ face of
                | @STYLE_FACE(t) => let
                        val tf = t.file
                        val () = t.file := file
                        val () = file := tf
                        val ti = t.info
                        val () = t.info := info
                        val () = info := ti
                        val tl = t.loca
                        val () = t.loca := loca
                        val () = loca := tl
                        val tc = t.cff_ctx
                        val () = t.cff_ctx := cff_ctx
                        val () = cff_ctx := tc
                    in
                        fold@(face)
                    end
        in
            fold@(held)
        end
    | None_vt() => ()

implement swap_style(f, face) =
    case+ f of
    | @FONT(s) => let
            val () =
                case+ face of
                | StyleFaceStrong() =>
                    face_exchange(s.file, s.info, s.loca, s.cff_ctx, s.strong_face)
                | StyleFaceItalic() =>
                    face_exchange(s.file, s.info, s.loca, s.cff_ctx, s.italic_face)
                | StyleFaceLight() => face_exchange(s.file, s.info, s.loca, s.cff_ctx, s.light_face)
        in
            fold@(f)
        end

(* The glyphs of a style face are the primary's when the counts and units per em agree. *)
fun same_glyphs(primary: SfntMetadata, info: SfntInfo): bool =
    primary.present
        andalso ieq(primary.info.glyphs, info.glyphs)
        andalso ieq(primary.info.units, info.units)

fun style_built(b0: Buf, info: SfntInfo, loca: SfntLoca): StyleFace_ = let
    val @(cff_ctx, b) = fallback_cff_ctx(b0, info)
in
    STYLE_FACE(@{file = b, info = @{present = true, info = info}, loca = loca, cff_ctx = cff_ctx})
end

fun style_put(held: &Option_vt(StyleFace_) >> _, face: StyleFace_): void = let
    val old = held
    val () = held := Some_vt(face)
in
    release_style(old)
end

fun style_drop(held: &Option_vt(StyleFace_) >> _): void = let
    val old = held
    val () = held := None_vt()
in
    release_style(old)
end

implement install_style(f, face, b, info, loca) =
    case+ f of
    | @FONT(s) =>
        if same_glyphs(s.info, info) andalso ieq(buf_len(b), info.image) then let
            val built = style_built(b, info, loca)
            val () =
                case+ face of
                | StyleFaceStrong() => style_put(s.strong_face, built)
                | StyleFaceItalic() => style_put(s.italic_face, built)
                | StyleFaceLight() => style_put(s.light_face, built)
        in
            fold@(f);
            true
        end else let
            val () = fold@(f)
            val () = buf_free(b)
            val () = sfnt_loca_free(loca)
        in
            false
        end

implement drop_style_faces(f) =
    case+ f of
    | @FONT(s) => let
            val () = style_drop(s.strong_face)
            val () = style_drop(s.italic_face)
            val () = style_drop(s.light_face)
        in
            fold@(f)
        end

fun held_style(held: !Option_vt(StyleFace_)): bool =
    case+ held of
    | Some_vt(_) => true
    | None_vt() => false

implement font_has_style_face(f, face) =
    case+ f of
    | @FONT(s) => let
            val h =
                case+ face of
                | StyleFaceStrong() => held_style(s.strong_face)
                | StyleFaceItalic() => held_style(s.italic_face)
                | StyleFaceLight() => held_style(s.light_face)
        in
            fold@(f);
            h
        end

implement drop_tex(f) =
    case+ f of
    | @FONT(s) => let
            val t = s.tex
            val () = s.tex := ztex()
            val () = fold@(f)
        in
            rend_tex_free(t)
        end

(* The glyph of a scalar is read from the installed face's character map, filled from its cmap
   when the face was installed (sfnt_direct_fill_bound); the other lookups read the installed face's
   bytes under its proven info. *)
implement cmap_gid(f, cp) =
    case+ f of
    | @FONT(s) => let
            val gid =
                if s.info.present then
                    sfnt_map_n(s.dir, cp)
                else
                    0
        in
            fold@(f);
            gid
        end

implement glyph_location(f, gid) =
    case+ f of
    | @FONT(s) => let
            val win =
                if s.info.present then
                    sfnt_glyph_window_in(s.file, s.loca, gid)
                else
                    @{image = 0, offset = 0, length = 0}
        in
            fold@(f);
            win
        end

implement hmtx_adv(f, gid) =
    case+ f of
    | @FONT(s) => let
            val advance =
                if s.info.present then let
                    val metric = sfnt_metrics_in(s.file, s.info.info, gid)
                in
                    metric.advance
                end else
                    0
        in
            fold@(f);
            advance
        end

implement pt_set(f, i, x, y, on) = let
    val () =
        case+ f of
        | @FONT(s) => let
                val () = bufn_set32(s.xs, i, x)
                val () = bufn_set32(s.ys, i, y)
                val () = bufn_set(s.fl, i, on)
            in
                fold@(f)
            end
in
end
