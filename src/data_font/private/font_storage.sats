staload "foundation/pixel.sats"
(* Private capability contract: Font resource ownership and private storage access. *)
staload "mem.sats"
staload "flag.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "foundation/arith.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/raster/font_decompose.sats"

(* A 16.16 number of a Type 2 charstring (an operand, a coordinate): every 32-bit word is one, and
   the record keeps it apart from font units and pixels. *)
typedef Cff16 = @{
    fx = I32
}

(* The flag byte of an outline point: the glyf flags while the glyph is read, FreeType's curve tag
   after. *)
typedef PointFlag = [v:nat | v < 256] int(v)

fun f_registry(f: !Font):<> [n:pos] int(n)
(* The metrics of the installed face are the facts of its SfntInfo: units per em 0 .. 16384 (0 for none),
   the hhea words ascender, descender and line gap as int16. *)
fun font_get_units(f: !Font):<!ntm> SfntUnits
fun font_get_ascender(f: !Font):<> SfntMetric
fun font_get_descender(f: !Font):<> SfntMetric
fun font_get_line_gap(f: !Font):<> SfntMetric
fun font_get_glyph_count(f: !Font):<> SfntU16
fun font_get_fallback_glyph_count(f: !Font):<> SfntU16
fun font_get_fallback_units(f: !Font):<!ntm> SfntUnits
fun font_get_symbol_glyph_count(f: !Font):<> SfntU16
fun font_get_symbol_units(f: !Font):<!ntm> SfntUnits
fun font_get_emoji_glyph_count(f: !Font):<> SfntU16
fun font_get_emoji_units(f: !Font):<!ntm> SfntUnits

(* Work-table capacities of the Font owner (words unless noted). The point and contour
   counts carry their capacity as a static bound: a producer checks once
   against the capacity and rejects the glyph, a consumer indexes below the count
   without any run-time check. *)
stadef POINT_CAP = 8192
stadef POINT_LIMIT = 3200
stadef CONTOUR_CAP = 512
stadef CACHE_SLOTS = 1024
typedef PointCount = [n:nat | n <= POINT_LIMIT] int(n)
typedef ContourCount = [n:nat | n <= CONTOUR_CAP] int(n)
typedef CacheSlot = [s:nat | s < CACHE_SLOTS] int(s)

fun font_get_point_count(f: !Font):<> PointCount
fun font_get_contour_count(f: !Font):<> ContourCount

(* The atlas pen: the cell the next glyph box goes to and the height of the row it is in. The pen
   never leaves the atlas (font_atlas_plan proves every box and its 2-pixel margin inside it), and a
   row is as high as the tallest box of the row, at most 254. *)
typedef AtlasPen = [n:nat | n <= 1023] int(n)
typedef AtlasRow = [n:nat | n <= 254] int(n)

fun font_get_pen_x(f: !Font):<> AtlasPen
fun font_get_pen_y(f: !Font):<> AtlasPen
fun font_get_row_h(f: !Font):<> AtlasRow
fun font_set_ascender(f: !Font, v: SfntMetric):<!wrt> void
fun font_set_descender(f: !Font, v: SfntMetric):<!wrt> void
fun font_set_line_gap(f: !Font, v: SfntMetric):<!wrt> void
fun font_set_point_count{n:nat | n <= POINT_LIMIT}(f: !Font, v: int(n)):<!wrt> void
fun font_set_contour_count{n:nat | n <= CONTOUR_CAP}(f: !Font, v: int(n)):<!wrt> void
fun font_set_pen_x(f: !Font, v: AtlasPen):<!wrt> void
fun font_set_pen_y(f: !Font, v: AtlasPen):<!wrt> void
fun font_set_row_h(f: !Font, v: AtlasRow):<!wrt> void
fun font_set_has_ttf(f: !Font, v: Toggle):<!wrt> void
fun font_set_line_h(f: !Font, v: PxNat):<!wrt> void
fun font_set_ascender_px(f: !Font, v: PxNat):<!wrt> void
fun put_file(f: !Font, b: Buf):<1> void
(* Reads of the installed face's bytes at offsets proven below n, the length of the image
   they were proven in (a glyph window or a CFF span of the face); the bytes are compared with
   n once per read and a face of another length is reported and read as 0. *)
fun file_u8_at{n,p:nat | p < n}(f: !Font, n: int(n), p: int(p)):<1> [v:nat | v < 256] int(v)
fun file_u16_at{n,p:nat | p + 2 <= n}(
    f: !Font,
    n: int(n),
    p: int(p)
):<1> [v:nat | v <= 65535] int(v)
fun file_i16_at{n,p:nat | p + 2 <= n}(
    f: !Font,
    n: int(n),
    p: int(p)
):<1> [v:int | v >= ~32768; v <= 32767] int(v)
fun font_cff_i32_at{n,p:nat | p + 4 <= n}(f: !Font, n: int(n), p: int(p)):<1> Cff16
fun clear_atlas(f: !Font):<!ntm,!wrt> void
(* Each install answers how the face was bound to its bytes (SfntBind). *)
fun install_face_tables(f: !Font, info: SfntInfo, loca: SfntLoca):<1> SfntBind

(* The faces held beside the primary, tried in this order for a code point the primary does not map. *)
datatype SideFace =
      SideFallback
    | SideSymbol
    | SideEmoji

fun swap_fb(f: !Font):<!ntm,!wrt> void
fun install_fallback(f: !Font, b: Buf, info: SfntInfo, loca: SfntLoca):<1> SfntBind
fun font_has_fb(f: !Font):<1> bool
fun swap_sy(f: !Font):<!ntm,!wrt> void
fun install_symbol(f: !Font, b: Buf, info: SfntInfo, loca: SfntLoca):<1> SfntBind
fun font_has_sy(f: !Font):<1> bool
fun swap_em(f: !Font):<!ntm,!wrt> void
fun install_emoji(f: !Font, b: Buf, info: SfntInfo, loca: SfntLoca):<1> SfntBind
fun font_has_em(f: !Font):<1> bool
(* A style face of the primary: installed (true) only when its glyph count and units per em are
   the installed primary's and its tables were read from its bytes; refused (false, the face
   released) otherwise. A swap trades its bytes and tables with the primary's (its character
   map is not used: the glyph id is the primary's); two swaps restore the primary, and a swap
   of a face not loaded changes nothing. Dropping them is part of installing another primary. *)
fun install_style(f: !Font, face: StyleFace, b: Buf, info: SfntInfo, loca: SfntLoca):<1> bool
fun swap_style(f: !Font, face: StyleFace):<!ntm,!wrt> void
fun drop_style_faces(f: !Font):<1> void
(* The atlas texture is out of date: the next ensure_tex makes a new one and frees it. *)
fun drop_tex(f: !Font):<1> void
fun cmap_gid(f: !Font, cp: Nat):<1> SfntU16
(* The glyf bytes of glyph gid of the installed face, proven inside its image (the empty window for an id outside it). *)
fun glyph_location{g:nat}(f: !Font, gid: int(g)):<1> SfntWindow
(* The horizontal metrics of glyph gid of the installed face (0 and 0 without one). *)
fun hmtx_metrics{g:nat}(f: !Font, gid: int(g)):<1> GlyphMetrics
fun pt_set{i:nat | i < POINT_CAP}(
    f: !Font,
    i: int(i),
    x: Outline26,
    y: Outline26,
    on: PointFlag
):<!wrt> void
fun pt_x{i:nat | i < POINT_CAP}(f: !Font, i: int(i)):<> OutlineCoord
fun pt_y{i:nat | i < POINT_CAP}(f: !Font, i: int(i)):<> OutlineCoord
fun pt_on{i:nat | i < POINT_CAP}(f: !Font, i: int(i)):<> PointFlag
fun end_set{i:nat | i < CONTOUR_CAP}(f: !Font, i: int(i), v: ContourEnd):<!wrt> void
fun end_get{i:nat | i < CONTOUR_CAP}(f: !Font, i: int(i)):<> ContourEnd
fun set_x{i:nat | i < POINT_CAP}(f: !Font, i: int(i), x: OutlineCoord):<!wrt> void
fun set_fl{i:nat | i < POINT_CAP}(f: !Font, i: int(i), v: PointFlag):<!wrt> void
(* The component record at p of the glyph bytes o .. o+l proven inside an image of n bytes (a window of
   glyph_location); bytes of another length are reported and read as an invalid component. *)
fun component_at{n,o,l,p:nat | o + l <= n; p <= l}(
    f: !Font,
    n: int(n),
    o: int(o),
    l: int(l),
    p: int(p)
):<1> ComponentReadOf(p, l)
(* The pixel box of the loaded outline (its points in 26.6, see font_decompose). *)
fun font_outline_box(f: !Font):<> PixelBox
(* The loaded outline drawn as FreeType's grey renderer draws it into the atlas box w x h at
   (x0, y0), box its pixel box (a refused outline draws the box blank). *)
fun font_outline_draw
    {x0,y0,w,h:nat | x0 + w <= 1024; y0 + h <= 1024; 1 <= w; w <= 254; 1 <= h; h <= 254}
(f: !Font, box: PixelBox, x0: int(x0), y0: int(y0), w: int(w), h: int(h)):<!wrt> void
(* The atlas is always 1024 x 1024 bytes: row-major y*1024 + x. *)
fun atlas_get{x,y:nat | x < 1024; y < 1024}(
    f: !Font,
    x: int(x),
    y: int(y)
):<> [v:nat | v < 256] int(v)

(* One slot of the glyph cache, 12 words: the key it holds (used is 0 in a free slot; kind and style
   are the codes of font_cache_key.dats) and the glyph's metrics. *)
typedef GlyphCacheRow = [x,y,w,h:nat | GLYPH_BOX(x,y,w,h)] @{
    used = natLte(1),
    kind = natLte(4),
    style = natLte(3),
    value = Nat,
    ppem = FontPx,
    ax = GlyphAdvance,
    bx = Px,
    top = Px,
    bw = int(w),
    bh = int(h),
    x0 = int(x),
    y0 = int(y)
}

fun cache_row(f: !Font, slot: CacheSlot):<> GlyphCacheRow
(* The slot no longer holds a glyph. *)
fun cache_free_row(f: !Font, slot: CacheSlot):<!wrt> void
fun cache_set_row(f: !Font, slot: CacheSlot, row: GlyphCacheRow):<!wrt> void
fun ensure_tex(f: !Font, r: !Rend):<1> void
(* The rectangle lies inside the atlas: its origin, size and extent are facts of the call. *)
fun upload_atlas{x,y,w,h:nat | w > 0; h > 0; x + w <= 1024; y + h <= 1024}(
    f: !Font,
    r: !Rend,
    tex: Tex,
    x: int(x),
    y: int(y),
    w: int(w),
    h: int(h)
):<1> void
fun font_note_primary_path(f: !Font, path: string):<1> void
fun font_note_fallback_path(f: !Font, path: string):<1> void
fun font_outline_is_cff(f: !Font):<> bool
fun font_cff_glyph_window{g:nat}(f: !Font, gid: int(g)):<1> SfntWindowSlot
(* The subroutines of a glyph are found once (font_cff_glyph_subrs); a call names one by its
   unbiased operand (sfnt_cff_gsubr / sfnt_cff_lsubr). *)
fun font_cff_glyph_subrs{g:nat}(f: !Font, gid: int(g)):<1> SfntCffSubrs
fun font_cff_glyph_matrices{g:nat}(f: !Font, gid: int(g)):<1> SfntCffMatrices
fun font_cff_operand{n,o,l,p:nat | o + l <= n; p < l}(
    f: !Font,
    image: int(n),
    offset: int(o),
    length: int(l),
    p: int(p)
):<1> SfntCffOperandOf(p, l)
fun font_cff_gsubr{i:int}(f: !Font, subrs: SfntCffSubrs, operand: int(i)):<1> SfntWindowSlot
fun font_cff_lsubr{i:int}(f: !Font, subrs: SfntCffSubrs, operand: int(i)):<1> SfntWindowSlot

(* The words of a charstring at work: its operand stack (48 of them), then its 32 transient ones (put
   and get). *)
stadef CFF_WORDS = 80

fun font_cff_stk_get{i:nat | i < CFF_WORDS}(f: !Font, i: int(i)):<> Cff16
fun font_cff_stk_set{i:nat | i < CFF_WORDS}(f: !Font, i: int(i), v: Cff16):<!wrt> void
