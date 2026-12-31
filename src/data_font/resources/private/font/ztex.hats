(* One more report of this Font among the reports it holds, newest first. *)
fn report_put(reports: &WorkReports >> WorkReports, what: FontReport):<!wrt> void = let
    val held = reports
in
    reports := WorkReportsCons(ReportFont(what), held)
end

(* The reports a Font opens with: the face id counter's, when it was found broken. *)
fn reports_opened(counter: RegistryCounter):<> WorkReports =
    case+ counter of
    | RegistryCounts() => WorkReportsNil()
    | RegistryRestarted() => WorkReportsCons(ReportFont(ReportRegistryCounter()), WorkReportsNil())

(* The words are cleared one by one: 4*i+4 <= c holds from the invariant i + r = c/4. *)
fun zero_words{c:nat | c <= SZ_MAX}{i,r:nat | 4 * (i + r) <= c} .<r>. (
    b: !BufN(c),
    i: int(i),
    r: int(r)
):<!wrt> void =
    if r = 0 then
        ()
    else let
        val () = bufn_set32(b, i, 0)
    in
        zero_words(b, i + 1, r - 1)
    end

fn glyph_cache_row_free():<> GlyphCacheRow =
    @{
        used = 0,
        kind = 0,
        style = 0,
        value = 0,
        ppem = 0,
        ax = 0,
        bx = 0,
        top = 0,
        bw = 0,
        bh = 0,
        x0 = 0,
        y0 = 0
    }

implement font_open() = let
    val taken = font_registry_next()
in
    FONT(@{
        file = buf_make(FONT_OPEN_FILE_INITIAL_BYTES),
        dir = sfnt_charmap_make(),
        fb_dir = sfnt_charmap_make(),
        sy_dir = sfnt_charmap_make(),
        em_dir = sfnt_charmap_make(),
        fb_file = None_vt(),
        sy_file = None_vt(),
        em_file = None_vt(),
        strong_face = None_vt(),
        italic_face = None_vt(),
        light_face = None_vt(),
        info = sfnt_metadata_empty(),
        fb_info = sfnt_metadata_empty(),
        sy_info = sfnt_metadata_empty(),
        em_info = sfnt_metadata_empty(),
        loca = SfntNoLoca(),
        fb_loca = SfntNoLoca(),
        sy_loca = SfntNoLoca(),
        em_loca = SfntNoLoca(),
        atlas = bufn_make(FONT_ATLAS_BYTES),
        cache = mem_array_make_elt<GlyphCacheRow>(i2sz(FONT_CACHE_ROWS), glyph_cache_row_free()),
        xs = outline_axis_make(),
        ys = outline_axis_make(),
        fl = bufn_make(FONT_FLAG_BYTES),
        ends = outline_ends_make(),
        cells = gray_cells_make(),
        arcs = gray_arcs_make(),
        px = 16,
        density = DENSITY_ONE,
        asc = 0,
        desc = 0,
        lgap = 0,
        npts = 0,
        nends = 0,
        pen_x = 2,
        pen_y = 2,
        row_h = 0,
        aw = FONT_ATLAS_WIDTH_PIXELS,
        ah = FONT_ATLAS_HEIGHT_PIXELS,
        tex = tex_none(),
        old_tex = tex_none(),
        has_ttf = Off,
        line_h = 18,
        asc_px = 14,
        fb_has = Off,
        sy_has = Off,
        em_has = Off,
        native_primary = None_vt(),
        native_fallback = None_vt(),
        native_symbol = None_vt(),
        native_emoji = None_vt(),
        native_generation = 0,
        native_fb_generation = 0,
        native_sy_generation = 0,
        native_em_generation = 0,
        cff_ctx = sfnt_cff_context_empty(),
        fb_cff_ctx = sfnt_cff_context_empty(),
        sy_cff_ctx = sfnt_cff_context_empty(),
        em_cff_ctx = sfnt_cff_context_empty(),
        cff_stk = mem_array_make_elt<Cff16>(i2sz(FONT_CFF_STACK_WORDS), @{fx = 0}),
        text_session = None_vt(),
        registry = taken.id,
        source_id = 0,
        primary_path = buf_make(0),
        fallback_path = buf_make(0),
        tally = work_tally_zero(),
        reports = reports_opened(taken.counter)
    })
end

fun release_fallback(file: Option_vt(Buf)):<1> void =
    case+ file of
    | ~None_vt() => ()
    | ~Some_vt(b) => buf_free(b)

fun release_style(held: Option_vt(StyleFace_)):<1> void =
    case+ held of
    | ~None_vt() => ()
    | ~Some_vt(face) => let
            val+ ~STYLE_FACE(t) = face
            val () = buf_free(t.file)
        in
            sfnt_loca_free(t.loca)
        end

implement font_free(f) = let
    val+ ~FONT(s) = f
    val () = font_text_session_release(s.text_session)
    val () = font_native_cache_release(s.native_primary)
    val () = font_native_cache_release(s.native_fallback)
    val () = font_native_cache_release(s.native_symbol)
    val () = font_native_cache_release(s.native_emoji)
    val () = buf_free(s.file)
    val () = sfnt_charmap_free(s.dir)
    val () = sfnt_charmap_free(s.fb_dir)
    val () = sfnt_charmap_free(s.sy_dir)
    val () = sfnt_charmap_free(s.em_dir)
    val () = release_fallback(s.fb_file)
    val () = release_fallback(s.sy_file)
    val () = release_fallback(s.em_file)
    val () = release_style(s.strong_face)
    val () = release_style(s.italic_face)
    val () = release_style(s.light_face)
    val () = sfnt_loca_free(s.loca)
    val () = sfnt_loca_free(s.fb_loca)
    val () = sfnt_loca_free(s.sy_loca)
    val () = sfnt_loca_free(s.em_loca)
    val () = buf_free(s.primary_path)
    val () = buf_free(s.fallback_path)
    val () = bufn_free(s.atlas)
    val () = mem_array_free<GlyphCacheRow>(s.cache, i2sz(FONT_CACHE_ROWS))
    val () = outline_axis_free(s.xs)
    val () = outline_axis_free(s.ys)
    val () = bufn_free(s.fl)
    val () = outline_ends_free(s.ends)
    val () = gray_cells_free(s.cells)
    val () = mem_array_free<Cff16>(s.cff_stk, i2sz(FONT_CFF_STACK_WORDS))
    val () = work_reports_free(s.reports)
in
    gray_arcs_free(s.arcs)
end

implement font_count(f, k) =
    case+ f of
    | @FONT(s) => let
            val () = s.tally := work_tally_count(s.tally, k)
        in
            fold@(f)
        end

implement font_count_amount{n}(f, k, n) =
    case+ f of
    | @FONT(s) => let
            val () = s.tally := work_tally_add(s.tally, k, n)
        in
            fold@(f)
        end

implement font_tally_take(f) =
    case+ f of
    | @FONT(s) => let
            val t = s.tally
            val () = s.tally := work_tally_zero()
        in
            fold@(f);
            t
        end

implement font_report(f, x) =
    case+ f of
    | @FONT(s) => let
            val held = s.reports
            val () = s.reports := WorkReportsCons(x, held)
        in
            fold@(f)
        end

implement font_reports_take(f) =
    case+ f of
    | @FONT(s) => let
            val held = s.reports
            val () = s.reports := WorkReportsNil()
        in
            fold@(f);
            work_reports_in_order(held)
        end

implement font_work_add(f, work) =
    case+ f of
    | @FONT(s) => let
            var held: PendingWork = @{tally = s.tally, reports = s.reports}
            val () = pending_work_join(held, work)
            val () = s.tally := held.tally
            val () = s.reports := held.reports
        in
            fold@(f)
        end

implement font_release(slot) =
    case+ slot of
    | ~None_vt() => ()
    | ~Some_vt(f) => font_free(f)

implement font_get_px(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.px
        in
            fold@(f);
            value
        end

implement font_get_density(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.density
        in
            fold@(f);
            value
        end

implement font_set_density_of(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.density := v
        in
            fold@(f)
        end

implement f_registry(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.registry
        in
            fold@(f);
            value
        end

fun present_units(m: SfntMetadata):<!ntm> SfntUnits = if m.present then m.info.units else 0

(* The face counts are read from the installed face (0 for none): one source of truth that
   moves with the face when a fallback is swapped in. The units per em of an absent face read 0
   here (the empty face states 16, the least a parsed face carries). *)
implement font_get_units(f) =
    case+ f of
    | @FONT(s) => let
            val value = present_units(s.info)
        in
            fold@(f);
            value
        end

implement font_get_ascender(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.asc
        in
            fold@(f);
            value
        end

implement font_get_descender(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.desc
        in
            fold@(f);
            value
        end

implement font_get_line_gap(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.lgap
        in
            fold@(f);
            value
        end

implement font_get_fallback_glyph_count(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.fb_info.info.glyphs
        in
            fold@(f);
            value
        end

implement font_get_fallback_units(f) =
    case+ f of
    | @FONT(s) => let
            val value = present_units(s.fb_info)
        in
            fold@(f);
            value
        end

implement font_get_symbol_glyph_count(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.sy_info.info.glyphs
        in
            fold@(f);
            value
        end

implement font_get_symbol_units(f) =
    case+ f of
    | @FONT(s) => let
            val value = present_units(s.sy_info)
        in
            fold@(f);
            value
        end

implement font_get_emoji_glyph_count(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.em_info.info.glyphs
        in
            fold@(f);
            value
        end

implement font_get_emoji_units(f) =
    case+ f of
    | @FONT(s) => let
            val value = present_units(s.em_info)
        in
            fold@(f);
            value
        end

implement font_get_glyph_count(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.info.info.glyphs
        in
            fold@(f);
            value
        end

implement font_get_point_count(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.npts
        in
            fold@(f);
            value
        end

implement font_get_contour_count(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.nends
        in
            fold@(f);
            value
        end

implement font_get_pen_x(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.pen_x
        in
            fold@(f);
            value
        end

implement font_get_pen_y(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.pen_y
        in
            fold@(f);
            value
        end

implement font_get_row_h(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.row_h
        in
            fold@(f);
            value
        end

implement font_set_px_of(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.px := v
        in
            fold@(f)
        end

implement font_set_ascender(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.asc := v
        in
            fold@(f)
        end

implement font_set_descender(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.desc := v
        in
            fold@(f)
        end

implement font_set_line_gap(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.lgap := v
        in
            fold@(f)
        end

implement font_set_point_count(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.npts := v
        in
            fold@(f)
        end

implement font_set_contour_count(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.nends := v
        in
            fold@(f)
        end

implement font_set_pen_x(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.pen_x := v
        in
            fold@(f)
        end

implement font_set_pen_y(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.pen_y := v
        in
            fold@(f)
        end

implement font_set_row_h(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.row_h := v
        in
            fold@(f)
        end

implement font_set_has_ttf(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.has_ttf := v
        in
            fold@(f)
        end

implement font_set_line_h(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.line_h := v
        in
            fold@(f)
        end

implement font_set_ascender_px(f, v) =
    case+ f of
    | @FONT(s) => let
            val () = s.asc_px := v
        in
            fold@(f)
        end

implement font_has_ttf(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.has_ttf
        in
            fold@(f);
            value
        end

implement font_line_h(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.line_h
        in
            fold@(f);
            value
        end

implement font_asc(f) =
    case+ f of
    | @FONT(s) => let
            val value = s.asc_px
        in
            fold@(f);
            value
        end
