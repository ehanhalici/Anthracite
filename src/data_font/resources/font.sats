staload "mem.sats"
staload "effect/need.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/sfnt/sfnt.sats"
staload "foundation/pixel.sats"
staload "foundation/arith.sats"
staload "foundation/work_tally.sats"

(* A glyph's advance in pixels: the face's advance (a uint16 in font units) times the size (at most
   FONT_PX_MAX = 96) over the units per em, rounded half up, so at most 65535 * 96 = 6291360; the bound
   below 2^24 is what the glyph cache stores it in (three bytes). A screen coordinate (PxNat). *)
stadef GLYPH_ADVANCE_MAX = 16777215
typedef GlyphAdvance = [v:nat | v <= GLYPH_ADVANCE_MAX] int(v)

(* The atlas is a square of FONT_ATLAS_SIDE pixels, fixed when the Font is opened (no writer of
   its size exists). A glyph's bitmap is at most GLYPH_SIDE_MAX pixels on a side (the grey raster's
   GRAY_SIDE_MAX). *)
stadef FONT_ATLAS_SIDE = 1024
stadef GLYPH_SIDE_MAX = 254

(* The bitmap of a glyph is the w x h box at x, y of the atlas; a glyph with no ink has an empty
   one. *)
stadef GLYPH_BOX(x:int,y:int,w:int,h:int) =
    x + w <= FONT_ATLAS_SIDE
        && y + h <= FONT_ATLAS_SIDE
        && w <= GLYPH_SIDE_MAX
        && h <= GLYPH_SIDE_MAX

(* ax is the advance, bx and top the bearings (the bitmap's left column from the pen, its top row
   above the baseline), all in pixels. *)
typedef gmet = [x,y,w,h:nat | GLYPH_BOX(x,y,w,h)] @{
    ax = GlyphAdvance,
    bx = Px,
    top = Px,
    bw = int(w),
    bh = int(h),
    x0 = int(x),
    y0 = int(y),
    ok = Toggle
}

(* The face a glyph is drawn in. Shaping and layout always read the regular face; a styled glyph
   of the primary face takes its outline from the style face loaded for that style (StyleFace),
   the same glyph id, with the same advance. A glyph with no style face of its own: a strong one
   is the regular outline grown outward by a stroke of synthetic emboldening
   (data_font/raster/private/font_embolden.sats) before it is scanned, its ink centred on the
   regular ink; an italic or light one is the regular glyph. Every glyph drawn differently from
   the regular one has its own glyph cache entry and atlas cell. Nullary constructors only: the
   style is an unboxed word inside the paint record and the cache key. *)
datatype FaceStyle =
      FaceRegular
    | FaceStrong
    | FaceItalic
    | FaceLight

(* The style faces of the primary face: IBM Plex Mono SemiBold, Light Italic and Light beside
   its Regular. *)
datatype StyleFace =
      StyleFaceStrong
    | StyleFaceItalic
    | StyleFaceLight

(* The listing keeps 16 bytes per face in a Buf (at most SZ_MAX bytes), so a table of more than
   EMBEDDED_FONTS_MAX faces is not read (the count is 0). *)
stadef EMBEDDED_FONTS_MAX = 67108863

absviewtype Font = ptr

(* The id a face's shaping cache is registered under (font_registry_next, from 1 on), and the same
   read from a face that may have no cache yet (~1). *)
typedef FaceId = [i:pos] int(i)
typedef FaceIdRead = [i:int | i == ~1 || i >= 1] int(i)

fun font_open():<1> Font
fun font_free(f: Font):<1> void
fun font_release(slot: Option_vt(Font)):<1> void
(* One more of k in the work this Font's thread counted (foundation/work_tally.sats). *)
fun font_count(f: !Font, k: WorkCount):<!wrt> void
(* n more of k in that work; an n of 0 or less adds nothing. *)
fun font_count_amount{n:int}(f: !Font, k: WorkAmount, n: int(n)):<!wrt> void
(* The counted work, the Font's tally left empty: the shell publishes it
   (core_runtime/work_publish.sats). *)
fun font_tally_take(f: !Font):<!wrt> WorkTally
(* One more report of the work on this Font's thread; the reports in the order they were made,
   the Font left with none (the shell logs them, core_runtime/work_publish.sats). *)
fun font_report(f: !Font, x: WorkReport):<!wrt> void
fun font_reports_take(f: !Font):<1> WorkReports
(* A face reads no file: a face built into the program (an embedded reference) needs no
   request (the need is None), a file face is the shell's answer to the need
   (core_runtime/font_files.sats). A face file outside the accepted size window, missing or
   unreadable is not loaded, and the verdict names which. The primary face is read up to FACE_FILE_MAX_BYTES, any
   other face up to the read limit. *)
fun font_face_need_primary(path: string):<1> Option_vt(Need(nk_file))
fun font_face_need_fallback(path: string):<1> Option_vt(Need(nk_file))

(* What became of a face asked for: taken into the Font, or why it was not. FaceUnread is a file
   that is not there or that its reader refused; FaceSizeRefused one outside the accepted size
   window of a primary face; FaceParseRefused bytes that are no face the Font can use;
   FaceStyleMismatch a style face whose glyphs are not the primary's. *)
datatype FaceVerdict =
      FaceTaken
    | FaceUnread
    | FaceSizeRefused
    | FaceParseRefused
    | FaceStyleMismatch

typedef FaceUse = @{
    verdict = FaceVerdict,
    note = SfntNote,
    bind = SfntBind
}

(* Whether the face is in the Font. *)
fun face_taken(use: FaceUse):<> bool

fun font_use_face(f: !Font, path: string, file: Option_vt(Answer(nk_file))):<1> FaceUse
fun font_use_fallback_face(f: !Font, path: string, file: Option_vt(Answer(nk_file))):<1> FaceUse
fun font_use_symbol_face(f: !Font, path: string, file: Option_vt(Answer(nk_file))):<1> FaceUse
fun font_use_emoji_face(f: !Font, path: string, file: Option_vt(Answer(nk_file))):<1> FaceUse
(* A style face of the loaded primary face. It is taken only when its glyphs are the primary's
   (the same glyph count and units per em); loading another primary face drops it. *)
fun font_use_style_face(
    f: !Font,
    face: StyleFace,
    path: string,
    file: Option_vt(Answer(nk_file))
):<1> FaceUse
fun font_has_style_face(f: !Font, face: StyleFace):<!ntm> bool

(* The build's default embedded face (IBM Plex Mono Regular) with its embedded style faces, then
   any other embedded face (without style faces); the last one's refusal when none loads (the shell then asks
   fontconfig). A style face that does not load leaves its style to the regular face. *)
fun font_load_embedded_default(f: !Font):<1> FaceUse
(* A fallback face (Arabic) is loaded: the shell asks fontconfig for one when not. *)
fun font_has_fallback(f: !Font):<1> bool
fun font_has_ttf(f: !Font):<> Toggle
fun font_set_px(f: !Font, px: int):<1> void

(* A pixel size: at most FONT_PX_MAX. The sizes a Font is set to come from font_set_px (8..80, the
   configured and zoomed size) and from the scaled draws (1..96); a size read back from outside the
   Font enters through font_set_px_val, which refuses one out of range. *)
stadef FONT_PX_MAX = 96
typedef FontPx = [n:nat | n <= FONT_PX_MAX] int(n)

fun font_get_px(f: !Font):<> FontPx
(* A size outside 0..FONT_PX_MAX is rejected visibly (event=font_set_px_val) and the stored size
   stays. *)
fun font_set_px_val(f: !Font, v: int):<1> void
(* A size already in range. *)
fun font_set_px_of(f: !Font, v: FontPx):<!wrt> void
(* Line height and ascender in pixels, as the metric setters compute them from the size and the
   face's metrics: screen coordinates. *)
fun font_line_h(f: !Font):<> PxNat
fun font_asc(f: !Font):<> PxNat
fun font_tex(f: !Font):<> uint

fun font_atlas_w(f: !Font):<> int(FONT_ATLAS_SIDE)
fun font_atlas_h(f: !Font):<> int(FONT_ATLAS_SIDE)
(* Lists the embedded faces in name order. paths holds "embedded:<name>" references,
   names the bare face names; meta has four words per face: path offset and bytes,
   name offset and bytes. meta comes back indexed by a capacity that holds the cnt records. *)
fun font_list_embedded(
    paths: &Buf >> _,
    names: &Buf >> _,
    meta: &Buf >> BufN(m),
    cnt: &int >> int(n)
):<1> #[n,m:nat | n <= EMBEDDED_FONTS_MAX; 16 * n <= m; m <= SZ_MAX] void
(* 1 when every self check passed, 0 otherwise. *)
fun font_selftest(r: !Rend):<1> [r:int | r >= 0; r <= 1] int(r)
(* Which face files the Font was loaded from (0 = none yet). Appends copies of
   the primary and fallback paths (empty when unset). *)
fun font_source_id(f: !Font):<> [n:nat] int(n)
fun font_source_paths(f: !Font, primary: &Buf >> _, fallback: &Buf >> _):<1> void
