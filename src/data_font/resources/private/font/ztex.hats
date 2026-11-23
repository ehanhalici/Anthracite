fun ztex(): uint = u_zero()

(* The words are cleared one by one: 4*i+4 <= c holds from the invariant i + r = c/4. *)
fun zero_words {c:nat}{i,r:nat | 4*(i+r) <= c} .<r>. (b: !BufN(c), i: int(i), r: int(r)): void =
  if r = 0 then () else let val () = bufn_set32(b, i, 0) in zero_words(b, i + 1, r - 1) end

(* The font blob is read through its indexed view: an offset is parsed once against the
   capacity (a table that points past the end of the file reads as 0, so the truncated
   structure fails its own validation) and the byte read itself is proven. *)
fun u8 {c:nat} (b: !BufN(c), o: int): int = let
  val k = airlock_int(o)
  val cap = bufn_capacity(b)
in
  if k < 0 then 0 else if k < cap then bufn_get(b, k) else 0
end

fun u16 {c:nat} (b: !BufN(c), o: int): int = u8(b, o) * 256 + u8(b, o + 1)

fun u32 {c:nat} (b: !BufN(c), o: int): int = let
  val hi = u16(b, o)
  val lo = u16(b, o + 2)
in
  anth_u32(hi, lo)
end

fun i16 {c:nat} (b: !BufN(c), o: int): int = let
  val v = u16(b, o)
in
  if v >= WORD16_SIGN_BIT then v - WORD16_MODULUS else v
end

implement font_open() = FONT(@{
  file= buf_make(FONT_OPEN_FILE_INITIAL_BYTES), fb_file= None_vt(), sy_file= None_vt(), em_file= None_vt(), info= sfnt_metadata_empty(), fb_info= sfnt_metadata_empty(), sy_info= sfnt_metadata_empty(), em_info= sfnt_metadata_empty()
, atlas= bufn_make(FONT_ATLAS_BYTES), cache= bufn_make(FONT_CACHE_BYTES)
, xs= bufn_make(FONT_POINT_BYTES), ys= bufn_make(FONT_POINT_BYTES), fl= bufn_make(FONT_FLAG_BYTES)
, ends= bufn_make(FONT_END_BYTES), edges= bufn_make(FONT_EDGE_BYTES), cov= bufn_make(FONT_COVERAGE_BYTES)
, px= 16, units= 0, asc= 0, desc= 0, lgap= 0
, num_h= 0, nglyph= 0, loca_fmt= Off
, cmap_off= ~1, glyf_off= ~1, loca_off= ~1, hmtx_off= ~1, kern_off= ~1
, npts= 0, nends= 0, nedges= 0
, pen_x= 2, pen_y= 2, row_h= 0
, aw= FONT_ATLAS_WIDTH_PIXELS, ah= FONT_ATLAS_HEIGHT_PIXELS, tex= ztex()
, has_ttf= Off, line_h= 18, asc_px= 14
, fb_has= Off
, fb_units= 0, fb_cmap= ~1, fb_glyf= ~1, fb_loca= ~1, fb_hmtx= ~1, fb_loca_fmt= Off
, fb_nglyph= 0, fb_num_h= 0
, fb_kern= ~1
, sy_has= Off
, sy_units= 0, sy_cmap= ~1, sy_glyf= ~1, sy_loca= ~1, sy_hmtx= ~1, sy_loca_fmt= Off
, sy_nglyph= 0, sy_num_h= 0
, sy_kern= ~1
, em_has= Off
, em_units= 0, em_cmap= ~1, em_glyf= ~1, em_loca= ~1, em_hmtx= ~1, em_loca_fmt= Off
, em_nglyph= 0, em_num_h= 0
, em_kern= ~1
, native_primary= None_vt(), native_fallback= None_vt(), native_symbol= None_vt(), native_emoji= None_vt(), native_generation= 0, native_fb_generation= 0, native_sy_generation= 0, native_em_generation= 0
, cff_ctx= sfnt_cff_context_empty(), fb_cff_ctx= sfnt_cff_context_empty(), sy_cff_ctx= sfnt_cff_context_empty(), em_cff_ctx= sfnt_cff_context_empty()
, cff_stk= bufn_make(FONT_CFF_STACK_BYTES), cff_ret= bufn_make(FONT_CFF_RETURN_BYTES)
, text_session= None_vt(), registry= font_registry_next()
, source_id= 0, primary_path= buf_make(0), fallback_path= buf_make(0)
})

fun release_fallback(file: Option_vt(Buf)): void = case+ file of
  | ~None_vt() => () | ~Some_vt(b) => buf_free(b)

implement font_free(f) = let
  val+~FONT(s) = f
  val () = font_text_session_release(s.text_session)
  val () = font_native_cache_release(s.native_primary)
  val () = font_native_cache_release(s.native_fallback)
  val () = font_native_cache_release(s.native_symbol)
  val () = font_native_cache_release(s.native_emoji)
  val () = rend_tex_free(s.tex)
  val () = buf_free(s.file)
  val () = release_fallback(s.fb_file)
  val () = release_fallback(s.sy_file)
  val () = release_fallback(s.em_file)
  val () = buf_free(s.primary_path)
  val () = buf_free(s.fallback_path)
  val () = bufn_free(s.atlas)
  val () = bufn_free(s.cache)
  val () = bufn_free(s.xs)
  val () = bufn_free(s.ys)
  val () = bufn_free(s.fl)
  val () = bufn_free(s.ends)
  val () = bufn_free(s.edges)
  val () = bufn_free(s.cff_stk)
  val () = bufn_free(s.cff_ret)
in
  bufn_free(s.cov)
end

implement font_get_px(f) = case+ f of
  | @FONT(s) => let val value = s.px in fold@(f); value end

implement f_registry(f) = case+ f of
  | @FONT(s) => let val value = s.registry in fold@(f); value end

implement font_get_units(f) = case+ f of
  | @FONT(s) => let val value = s.units in fold@(f); value end

implement font_get_ascender(f) = case+ f of
  | @FONT(s) => let val value = s.asc in fold@(f); value end

implement font_get_descender(f) = case+ f of
  | @FONT(s) => let val value = s.desc in fold@(f); value end

implement font_get_line_gap(f) = case+ f of
  | @FONT(s) => let val value = s.lgap in fold@(f); value end

fun f_get_num_h(f: !Font): int = case+ f of
  | @FONT(s) => let val value = s.num_h in fold@(f); value end

implement font_get_fallback_glyph_count(f) = case+ f of
  | @FONT(s) => let val value=s.fb_nglyph in fold@(f); value end
implement font_get_fallback_units(f) = case+ f of
  | @FONT(s) => let val value=s.fb_units in fold@(f); value end
implement font_get_symbol_glyph_count(f) = case+ f of
  | @FONT(s) => let val value=s.sy_nglyph in fold@(f); value end
implement font_get_symbol_units(f) = case+ f of
  | @FONT(s) => let val value=s.sy_units in fold@(f); value end
implement font_get_emoji_glyph_count(f) = case+ f of
  | @FONT(s) => let val value=s.em_nglyph in fold@(f); value end
implement font_get_emoji_units(f) = case+ f of
  | @FONT(s) => let val value=s.em_units in fold@(f); value end
implement font_get_glyph_count(f) = case+ f of
  | @FONT(s) => let val value = s.nglyph in fold@(f); value end

fun f_get_loca_fmt(f: !Font): Toggle = case+ f of
  | @FONT(s) => let val value = s.loca_fmt in fold@(f); value end

fun f_get_cmap_off(f: !Font): int = case+ f of
  | @FONT(s) => let val value = s.cmap_off in fold@(f); value end

implement font_get_glyf_off(f) = case+ f of
  | @FONT(s) => let val value = s.glyf_off in fold@(f); value end

fun f_get_loca_off(f: !Font): int = case+ f of
  | @FONT(s) => let val value = s.loca_off in fold@(f); value end

fun f_get_hmtx_off(f: !Font): int = case+ f of
  | @FONT(s) => let val value = s.hmtx_off in fold@(f); value end

implement font_get_kern_off(f) = case+ f of
  | @FONT(s) => let val value = s.kern_off in fold@(f); value end

implement font_get_point_count(f) = case+ f of
  | @FONT(s) => let val value = s.npts in fold@(f); value end

implement font_get_contour_count(f) = case+ f of
  | @FONT(s) => let val value = s.nends in fold@(f); value end

implement font_get_edge_count(f) = case+ f of
  | @FONT(s) => let val value = s.nedges in fold@(f); value end

implement font_get_pen_x(f) = case+ f of
  | @FONT(s) => let val value = s.pen_x in fold@(f); value end

implement font_get_pen_y(f) = case+ f of
  | @FONT(s) => let val value = s.pen_y in fold@(f); value end

implement font_get_row_h(f) = case+ f of
  | @FONT(s) => let val value = s.row_h in fold@(f); value end

(* The pixel size, line height and ascender fields are naturals: the setters test the incoming
   value once, a negative one is logged and refused (the stored value stays), never clamped. *)
implement font_set_px_val(f, v) = let val i = airlock_int(v) in
  if i >= 0 then (case+ f of | @FONT(s) => let val () = s.px := i in fold@(f) end)
  else println! ("event=font_set_px_val status=rejected reason=negative_px")
end

implement font_set_units(f, v) = case+ f of
  | @FONT(s) => let val () = s.units := v in fold@(f) end

implement font_set_ascender(f, v) = case+ f of
  | @FONT(s) => let val () = s.asc := v in fold@(f) end

implement font_set_descender(f, v) = case+ f of
  | @FONT(s) => let val () = s.desc := v in fold@(f) end

implement font_set_line_gap(f, v) = case+ f of
  | @FONT(s) => let val () = s.lgap := v in fold@(f) end

implement font_set_horizontal_metric_count(f, v) = case+ f of
  | @FONT(s) => let val () = s.num_h := v in fold@(f) end

implement font_set_glyph_count(f, v) = case+ f of
  | @FONT(s) => let val () = s.nglyph := v in fold@(f) end

implement font_set_loca_fmt(f, v) = case+ f of
  | @FONT(s) => let val () = s.loca_fmt := v in fold@(f) end

fun f_set_cmap_off(f: !Font, v: int): void = case+ f of
  | @FONT(s) => let val () = s.cmap_off := v in fold@(f) end

fun f_set_glyf_off(f: !Font, v: int): void = case+ f of
  | @FONT(s) => let val () = s.glyf_off := v in fold@(f) end

fun f_set_loca_off(f: !Font, v: int): void = case+ f of
  | @FONT(s) => let val () = s.loca_off := v in fold@(f) end

fun f_set_hmtx_off(f: !Font, v: int): void = case+ f of
  | @FONT(s) => let val () = s.hmtx_off := v in fold@(f) end

fun f_set_kern_off(f: !Font, v: int): void = case+ f of
  | @FONT(s) => let val () = s.kern_off := v in fold@(f) end

implement font_set_point_count(f, v) = case+ f of
  | @FONT(s) => let val () = s.npts := v in fold@(f) end

implement font_set_contour_count(f, v) = case+ f of
  | @FONT(s) => let val () = s.nends := v in fold@(f) end

implement font_set_edge_count(f, v) = case+ f of
  | @FONT(s) => let val () = s.nedges := v in fold@(f) end

implement font_set_pen_x(f, v) = case+ f of
  | @FONT(s) => let val () = s.pen_x := v in fold@(f) end

implement font_set_pen_y(f, v) = case+ f of
  | @FONT(s) => let val () = s.pen_y := v in fold@(f) end

implement font_set_row_h(f, v) = case+ f of
  | @FONT(s) => let val () = s.row_h := v in fold@(f) end

implement font_set_has_ttf(f, v) = case+ f of
  | @FONT(s) => let val () = s.has_ttf := v in fold@(f) end

implement font_set_line_h(f, v) = let val i = airlock_int(v) in
  if i >= 0 then (case+ f of | @FONT(s) => let val () = s.line_h := i in fold@(f) end)
  else println! ("event=font_set_line_h status=rejected reason=negative_line_height")
end

implement font_set_ascender_px(f, v) = let val i = airlock_int(v) in
  if i >= 0 then (case+ f of | @FONT(s) => let val () = s.asc_px := i in fold@(f) end)
  else println! ("event=font_set_ascender_px status=rejected reason=negative_ascender")
end

implement font_has_ttf(f) = case+ f of
  | @FONT(s) => let val value = s.has_ttf in fold@(f); value end

implement font_line_h(f) = case+ f of
  | @FONT(s) => let val value = s.line_h in fold@(f); value end

implement font_asc(f) = case+ f of
  | @FONT(s) => let val value = s.asc_px in fold@(f); value end
