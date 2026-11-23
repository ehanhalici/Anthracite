(* Private capability contract: Font resource ownership and private storage access. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

fun f_registry(f: !Font): [n:pos] int(n)
fun font_get_units(f: !Font): int
fun font_get_ascender(f: !Font): int
fun font_get_descender(f: !Font): int
fun font_get_line_gap(f: !Font): int
fun font_get_glyph_count(f: !Font): int
fun font_get_fallback_glyph_count(f: !Font): int
fun font_get_fallback_units(f: !Font): int
fun font_get_symbol_glyph_count(f: !Font): int
fun font_get_symbol_units(f: !Font): int
fun font_get_emoji_glyph_count(f: !Font): int
fun font_get_emoji_units(f: !Font): int
fun font_get_glyf_off(f: !Font): int
fun font_get_kern_off(f: !Font): int
(* Work-table capacities of the Font owner (words unless noted). The point, contour
   and edge counts carry their capacity as a static bound: a producer checks once
   against the capacity and rejects the glyph, a consumer indexes below the count
   without any run-time check. *)
stadef POINT_CAP = 8192
stadef POINT_LIMIT = 3200
stadef CONTOUR_CAP = 512
stadef EDGE_CAP = 10000
stadef COVERAGE_CAP = 65536
stadef CACHE_SLOTS = 1024
stadef CACHE_FIELDS = 12
typedef PointCount = [n:nat | n <= POINT_LIMIT] int(n)
typedef ContourCount = [n:nat | n <= CONTOUR_CAP] int(n)
typedef EdgeCount = [n:nat | n <= EDGE_CAP] int(n)
typedef CacheSlot = [s:nat | s < CACHE_SLOTS] int(s)
fun font_get_point_count(f: !Font): PointCount
fun font_get_contour_count(f: !Font): ContourCount
fun font_get_edge_count(f: !Font): EdgeCount
fun font_get_pen_x(f: !Font): int
fun font_get_pen_y(f: !Font): int
fun font_get_row_h(f: !Font): int
fun font_set_units(f: !Font, v: int): void
fun font_set_ascender(f: !Font, v: int): void
fun font_set_descender(f: !Font, v: int): void
fun font_set_line_gap(f: !Font, v: int): void
fun font_set_horizontal_metric_count(f: !Font, v: int): void
fun font_set_glyph_count(f: !Font, v: int): void
fun font_set_loca_fmt(f: !Font, v: Toggle): void
fun font_set_point_count {n:nat | n <= POINT_LIMIT} (f: !Font, v: int(n)): void
fun font_set_contour_count {n:nat | n <= CONTOUR_CAP} (f: !Font, v: int(n)): void
fun font_set_edge_count {n:nat | n <= EDGE_CAP} (f: !Font, v: int(n)): void
fun font_set_pen_x(f: !Font, v: int): void
fun font_set_pen_y(f: !Font, v: int): void
fun font_set_row_h(f: !Font, v: int): void
fun font_set_has_ttf(f: !Font, v: Toggle): void
(* A negative value is rejected visibly and the stored one stays. *)
fun font_set_line_h(f: !Font, v: int): void
fun font_set_ascender_px(f: !Font, v: int): void
fun put_file(f: !Font, b: Buf): void
fun file_u8(f: !Font, o: int): int
fun file_u16(f: !Font, o: int): int
fun file_i16(f: !Font, o: int): int
fun clear_atlas(f: !Font): void
fun install_face_tables(f: !Font, info: SfntInfo): void
fun swap_fb(f: !Font): void
fun install_fallback(f: !Font, b: Buf, info: SfntInfo): void
fun font_has_fb(f: !Font): bool
fun swap_sy(f: !Font): void
fun install_symbol(f: !Font, b: Buf, info: SfntInfo): void
fun font_has_sy(f: !Font): bool
fun swap_em(f: !Font): void
fun install_emoji(f: !Font, b: Buf, info: SfntInfo): void
fun font_has_em(f: !Font): bool
fun drop_tex(f: !Font): void
fun cmap_gid(f: !Font, cp: int): int
fun loca_at(f: !Font, gid: int): int
fun hmtx_adv(f: !Font, gid: int): int
fun pt_set {i:nat | i < POINT_CAP} (f: !Font, i: int(i), x: int, y: int, on: int): void
fun pt_x {i:nat | i < POINT_CAP} (f: !Font, i: int(i)): int
fun pt_y {i:nat | i < POINT_CAP} (f: !Font, i: int(i)): int
fun pt_on {i:nat | i < POINT_CAP} (f: !Font, i: int(i)): int
fun end_set {i:nat | i < CONTOUR_CAP} (f: !Font, i: int(i), v: int): void
fun end_get {i:nat | i < CONTOUR_CAP} (f: !Font, i: int(i)): int
(* A full edge table drops the edge, as before; the count never exceeds EDGE_CAP. *)
fun edge_push(f: !Font, x0: int, y0: int, x1: int, y1: int): void
fun edge_get {e,k:nat | e < EDGE_CAP; k < 4} (f: !Font, e: int(e), k: int(k)): int
fun set_x {i:nat | i < POINT_CAP} (f: !Font, i: int(i), x: int): void
fun set_fl {i:nat | i < POINT_CAP} (f: !Font, i: int(i), v: int): void
fun component_at(f: !Font, span: SfntSpan, p: int): ComponentRead
fun zero_cov(f: !Font): void
fun cov_set {i:nat | i < COVERAGE_CAP} (f: !Font, i: int(i), v: int): void
fun cov_get {i:nat | i < COVERAGE_CAP} (f: !Font, i: int(i)): int
(* The atlas is always 1024 x 1024 bytes: row-major y*1024 + x. *)
fun atlas_set {x,y:nat | x < 1024; y < 1024} (f: !Font, x: int(x), y: int(y), v: int): void
fun atlas_get {x,y:nat | x < 1024; y < 1024} (f: !Font, x: int(x), y: int(y)): int
fun cache_i {s,k:nat | s < CACHE_SLOTS; k < CACHE_FIELDS} (f: !Font, slot: int(s), k: int(k)): int
fun cache_s {s,k:nat | s < CACHE_SLOTS; k < CACHE_FIELDS} (f: !Font, slot: int(s), k: int(k), v: int): void
fun ensure_tex(f: !Font, r: !Rend): void
fun upload_atlas(f: !Font, r: !Rend, tex: uint, x: int, y: int, w: int, h: int): void
fun font_note_primary_path(f: !Font,path: string): void
fun font_note_fallback_path(f: !Font,path: string): void
fun font_outline_is_cff(f: !Font): bool
fun font_cff_glyph_span(f: !Font, gid: int): SfntOptional
fun font_cff_gsubr_count(f: !Font): int
fun font_cff_gsubr_span(f: !Font, idx: int): SfntOptional
fun font_cff_lsubr_count(f: !Font, gid: int): int
fun font_cff_lsubr_span(f: !Font, gid: int, idx: int): SfntOptional
(* The CFF operand stack has 64 words (the VM keeps at most 48 values); the return stack holds
   16 frames of 3 words (caller offset, length, resume pc). *)
fun font_cff_stk_get {i:nat | i < 64} (f: !Font, i: int(i)): int
fun font_cff_stk_set {i:nat | i < 64} (f: !Font, i: int(i), v: int): void
fun font_cff_ret_get {fr,k:nat | fr < 16; k < 3} (f: !Font, frame: int(fr), k: int(k)): int
fun font_cff_ret_set {fr,k:nat | fr < 16; k < 3} (f: !Font, frame: int(fr), k: int(k), v: int): void
fun font_cff_i32(f: !Font, off: int): int
