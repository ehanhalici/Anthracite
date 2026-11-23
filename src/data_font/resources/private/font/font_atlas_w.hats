implement font_atlas_w(f) = case+ f of
  | @FONT(s) => let val value = s.aw in fold@(f); value end

implement font_atlas_h(f) = case+ f of
  | @FONT(s) => let val value = s.ah in fold@(f); value end

implement font_tex(f) =
  case+ f of
  | @FONT(s) => let
      val t = s.tex
    in
      fold@(f); t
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

implement file_u8(f, o) =
  case+ f of
  | @FONT(s) => let
      val () = buf_index_var(s.file)
      val v = u8(s.file, o)
      val () = buf_unindex_var(s.file)
    in
      fold@(f); v
    end

implement file_u16(f, o) =
  case+ f of
  | @FONT(s) => let
      val () = buf_index_var(s.file)
      val v = u16(s.file, o)
      val () = buf_unindex_var(s.file)
    in
      fold@(f); v
    end

fun file_u32(f: !Font, o: int): int =
  case+ f of
  | @FONT(s) => let
      val () = buf_index_var(s.file)
      val v = u32(s.file, o)
      val () = buf_unindex_var(s.file)
    in
      fold@(f); v
    end

implement file_i16(f, o) =
  case+ f of
  | @FONT(s) => let
      val () = buf_index_var(s.file)
      val v = i16(s.file, o)
      val () = buf_unindex_var(s.file)
    in
      fold@(f); v
    end


fun zero_atlas(b: !BufN(FONT_ATLAS_BYTES)): void = let
  val () = zero_words(b, 0, 262144)
in bufn_set_len(b, 0) end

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


fun optional_offset(table: SfntOptional): int = case+ table of
  | ~NoSfntTable() => ~1 | ~HasSfntTable(span) => span.offset

implement install_face_tables(f, info) = case+ f of
  | @FONT(s) => let
      val () = s.info := @{present=true,info=info}
      val () = s.cmap_off := optional_offset(sfnt_table(s.file,info.tables,TableCmap()))
      val () = s.glyf_off := info.glyf.offset
      val () = s.loca_off := info.loca.offset
      val () = s.hmtx_off := info.hmtx.offset
      val () = s.kern_off := optional_offset(sfnt_table(s.file,info.tables,TableKern()))
      val () = s.cff_ctx := (case+ info.outline of
        | OutlineTrueType() => sfnt_cff_context_empty()
        | OutlineCff() => sfnt_cff_context(s.file, info.cff))
    in fold@(f) end

fun swap_fb_loca(f: !Font): void =
  case+ f of
  | @FONT(s) => let
      val tl = s.loca_off; val () = s.loca_off := s.fb_loca; val () = s.fb_loca := tl
      val th = s.hmtx_off; val () = s.hmtx_off := s.fb_hmtx; val () = s.fb_hmtx := th
      val tfmt = s.loca_fmt; val () = s.loca_fmt := s.fb_loca_fmt; val () = s.fb_loca_fmt := tfmt
      val tng = s.nglyph; val () = s.nglyph := s.fb_nglyph; val () = s.fb_nglyph := tng
      val tnh = s.num_h; val () = s.num_h := s.fb_num_h; val () = s.fb_num_h := tnh
    in
      fold@(f)
    end

(* The face fields swap with the fallback only when a fallback source is installed; the result says
   whether the swap happened, so the callers never swap half a face. *)
fun swap_fb_source(f: !Font): bool = case+ f of
  | @FONT(s) => let
      val fb = s.fb_file
    in
      case+ fb of
      | ~Some_vt(source) => let
          val previous = s.file
          val () = s.file := source
          val () = s.fb_file := Some_vt(previous)
          val ti = s.info; val () = s.info := s.fb_info; val () = s.fb_info := ti
          val tc = s.cff_ctx; val () = s.cff_ctx := s.fb_cff_ctx; val () = s.fb_cff_ctx := tc
          val tk = s.kern_off; val () = s.kern_off := s.fb_kern; val () = s.fb_kern := tk
        in fold@(f); true end
      | ~None_vt() => let
          val () = s.fb_file := None_vt()
        in fold@(f); false end
    end

fun swap_fb_fields(f: !Font): void = let
in
  case+ f of
  | @FONT(s) => let
      val tu = s.units
      val () = s.units := s.fb_units
      val () = s.fb_units := tu
      val tc = s.cmap_off
      val () = s.cmap_off := s.fb_cmap
      val () = s.fb_cmap := tc
      val tg = s.glyf_off
      val () = s.glyf_off := s.fb_glyf
      val () = s.fb_glyf := tg
      val () = fold@(f)
    in
      swap_fb_loca(f)
    end
end

implement swap_fb(f) = if swap_fb_source(f) then swap_fb_fields(f) else ()


(* The CFF context is built on the font blob, which then moves on to the Font. *)
fun cff_ctx_of(b: &Buf, info: SfntInfo): SfntCffContext =
  case+ info.outline of
  | OutlineTrueType() => sfnt_cff_context_empty()
  | OutlineCff() => sfnt_cff_context(b, info.cff)

fun fallback_cff_ctx(b0: Buf, info: SfntInfo): @(SfntCffContext, Buf) = let
  var b = b0
  val ctx = cff_ctx_of(b, info)
in @(ctx, b) end

implement install_fallback(f, b0, info) = let
  val cmap = optional_offset(sfnt_table(b0,info.tables,TableCmap()))
  val kern = optional_offset(sfnt_table(b0,info.tables,TableKern()))
  val @(cff_ctx, b) = fallback_cff_ctx(b0, info)
in case+ f of
  | @FONT(s) => let
      val () = font_native_cache_reset(s.native_fallback)
      val () = s.native_fb_generation := font_native_generation_next(s.native_fb_generation)
      val old = s.fb_file; val () = s.fb_file := Some_vt(b)
      val () = s.fb_info := @{present=true,info=info}
      val () = s.fb_cff_ctx := cff_ctx
      val () = s.fb_units := info.units
      val () = s.fb_loca_fmt := toggle_of(info.long_loca)
      val () = s.fb_cmap := cmap
      val () = s.fb_kern := kern
      val () = s.fb_glyf := info.glyf.offset
      val () = s.fb_loca := info.loca.offset
      val () = s.fb_hmtx := info.hmtx.offset
      val () = s.fb_nglyph := info.glyphs
      val () = s.fb_num_h := info.hmetrics
      val () = s.fb_has := On
      val () = fold@(f)
    in release_fallback(old) end
end

implement font_has_fb(f) =
  case+ f of
  | @FONT(s) => let
      val h = is_on(s.fb_has)
    in
      fold@(f); h
    end

fun swap_sy_loca(f: !Font): void =
  case+ f of
  | @FONT(s) => let
      val tl = s.loca_off; val () = s.loca_off := s.sy_loca; val () = s.sy_loca := tl
      val th = s.hmtx_off; val () = s.hmtx_off := s.sy_hmtx; val () = s.sy_hmtx := th
      val tfmt = s.loca_fmt; val () = s.loca_fmt := s.sy_loca_fmt; val () = s.sy_loca_fmt := tfmt
      val tng = s.nglyph; val () = s.nglyph := s.sy_nglyph; val () = s.sy_nglyph := tng
      val tnh = s.num_h; val () = s.num_h := s.sy_num_h; val () = s.sy_num_h := tnh
    in
      fold@(f)
    end

(* Same exchange as the fallback face, for the symbol slot. *)
fun swap_sy_source(f: !Font): bool = case+ f of
  | @FONT(s) => let
      val sy = s.sy_file
    in
      case+ sy of
      | ~Some_vt(source) => let
          val previous = s.file
          val () = s.file := source
          val () = s.sy_file := Some_vt(previous)
          val ti = s.info; val () = s.info := s.sy_info; val () = s.sy_info := ti
          val tc = s.cff_ctx; val () = s.cff_ctx := s.sy_cff_ctx; val () = s.sy_cff_ctx := tc
          val tk = s.kern_off; val () = s.kern_off := s.sy_kern; val () = s.sy_kern := tk
        in fold@(f); true end
      | ~None_vt() => let
          val () = s.sy_file := None_vt()
        in fold@(f); false end
    end

fun swap_sy_fields(f: !Font): void = let
in
  case+ f of
  | @FONT(s) => let
      val tu = s.units
      val () = s.units := s.sy_units
      val () = s.sy_units := tu
      val tc = s.cmap_off
      val () = s.cmap_off := s.sy_cmap
      val () = s.sy_cmap := tc
      val tg = s.glyf_off
      val () = s.glyf_off := s.sy_glyf
      val () = s.sy_glyf := tg
      val () = fold@(f)
    in
      swap_sy_loca(f)
    end
end

implement swap_sy(f) = if swap_sy_source(f) then swap_sy_fields(f) else ()

implement install_symbol(f, b0, info) = let
  val cmap = optional_offset(sfnt_table(b0,info.tables,TableCmap()))
  val kern = optional_offset(sfnt_table(b0,info.tables,TableKern()))
  val @(cff_ctx, b) = fallback_cff_ctx(b0, info)
in case+ f of
  | @FONT(s) => let
      val () = font_native_cache_reset(s.native_symbol)
      val () = s.native_sy_generation := font_native_generation_next(s.native_sy_generation)
      val old = s.sy_file; val () = s.sy_file := Some_vt(b)
      val () = s.sy_info := @{present=true,info=info}
      val () = s.sy_cff_ctx := cff_ctx
      val () = s.sy_units := info.units
      val () = s.sy_loca_fmt := toggle_of(info.long_loca)
      val () = s.sy_cmap := cmap
      val () = s.sy_kern := kern
      val () = s.sy_glyf := info.glyf.offset
      val () = s.sy_loca := info.loca.offset
      val () = s.sy_hmtx := info.hmtx.offset
      val () = s.sy_nglyph := info.glyphs
      val () = s.sy_num_h := info.hmetrics
      val () = s.sy_has := On
      val () = fold@(f)
    in release_fallback(old) end
end

implement font_has_sy(f) =
  case+ f of
  | @FONT(s) => let
      val h = is_on(s.sy_has)
    in
      fold@(f); h
    end

fun swap_em_loca(f: !Font): void =
  case+ f of
  | @FONT(s) => let
      val tl = s.loca_off; val () = s.loca_off := s.em_loca; val () = s.em_loca := tl
      val th = s.hmtx_off; val () = s.hmtx_off := s.em_hmtx; val () = s.em_hmtx := th
      val tfmt = s.loca_fmt; val () = s.loca_fmt := s.em_loca_fmt; val () = s.em_loca_fmt := tfmt
      val tng = s.nglyph; val () = s.nglyph := s.em_nglyph; val () = s.em_nglyph := tng
      val tnh = s.num_h; val () = s.num_h := s.em_num_h; val () = s.em_num_h := tnh
    in
      fold@(f)
    end

(* Same exchange as the fallback face, for the emoji slot. *)
fun swap_em_source(f: !Font): bool = case+ f of
  | @FONT(s) => let
      val sy = s.em_file
    in
      case+ sy of
      | ~Some_vt(source) => let
          val previous = s.file
          val () = s.file := source
          val () = s.em_file := Some_vt(previous)
          val ti = s.info; val () = s.info := s.em_info; val () = s.em_info := ti
          val tc = s.cff_ctx; val () = s.cff_ctx := s.em_cff_ctx; val () = s.em_cff_ctx := tc
          val tk = s.kern_off; val () = s.kern_off := s.em_kern; val () = s.em_kern := tk
        in fold@(f); true end
      | ~None_vt() => let
          val () = s.em_file := None_vt()
        in fold@(f); false end
    end

fun swap_em_fields(f: !Font): void = let
in
  case+ f of
  | @FONT(s) => let
      val tu = s.units
      val () = s.units := s.em_units
      val () = s.em_units := tu
      val tc = s.cmap_off
      val () = s.cmap_off := s.em_cmap
      val () = s.em_cmap := tc
      val tg = s.glyf_off
      val () = s.glyf_off := s.em_glyf
      val () = s.em_glyf := tg
      val () = fold@(f)
    in
      swap_em_loca(f)
    end
end

implement swap_em(f) = if swap_em_source(f) then swap_em_fields(f) else ()

implement install_emoji(f, b0, info) = let
  val cmap = optional_offset(sfnt_table(b0,info.tables,TableCmap()))
  val kern = optional_offset(sfnt_table(b0,info.tables,TableKern()))
  val @(cff_ctx, b) = fallback_cff_ctx(b0, info)
  (* The emoji face is shaped from its cmap and advances alone: its layout tables (a ccmp that
     deletes glyphs, which the substitution engine cannot) are not exposed to the shaper. *)
  val bare: SfntInfo = @{tables=0,units=info.units,ascender=info.ascender,descender=info.descender,
    line_gap=info.line_gap,glyphs=info.glyphs,hmetrics=info.hmetrics,long_loca=info.long_loca,
    outline=info.outline,glyf=info.glyf,loca=info.loca,cff=info.cff,hmtx=info.hmtx,cmap=info.cmap}
in case+ f of
  | @FONT(s) => let
      val () = font_native_cache_reset(s.native_emoji)
      val () = s.native_em_generation := font_native_generation_next(s.native_em_generation)
      val old = s.em_file; val () = s.em_file := Some_vt(b)
      val () = s.em_info := @{present=true,info=bare}
      val () = s.em_cff_ctx := cff_ctx
      val () = s.em_units := info.units
      val () = s.em_loca_fmt := toggle_of(info.long_loca)
      val () = s.em_cmap := cmap
      val () = s.em_kern := kern
      val () = s.em_glyf := info.glyf.offset
      val () = s.em_loca := info.loca.offset
      val () = s.em_hmtx := info.hmtx.offset
      val () = s.em_nglyph := info.glyphs
      val () = s.em_num_h := info.hmetrics
      val () = s.em_has := On
      val () = fold@(f)
    in release_fallback(old) end
end

implement font_has_em(f) =
  case+ f of
  | @FONT(s) => let
      val h = is_on(s.em_has)
    in
      fold@(f); h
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

implement cmap_gid(f, cp) = case+ f of
  | @FONT(s) => let
      val gid = if s.info.present then sfnt_map(s.file,s.info.info,cp) else 0
    in fold@(f); gid end

implement loca_at(f, gid) = let
  val off = f_get_loca_off(f)
  val fmt = f_get_loca_fmt(f)
in
  if off < 0 orelse gid < 0 then 0
  else if is_off(fmt) then file_u16(f, off + gid * 2) * 2
  else file_u32(f, off + gid * 4)
end

implement hmtx_adv(f, gid) = case+ f of
  | @FONT(s) => let
      val advance = if s.info.present then let val metric = sfnt_metrics(s.file,s.info.info,gid)
        in metric.advance end else 0
    in fold@(f); advance end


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
