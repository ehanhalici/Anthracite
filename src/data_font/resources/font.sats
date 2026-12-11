staload "mem.sats"
staload "effect/need.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/sfnt/sfnt.sats"
staload "foundation/pixel.sats"

(* A glyph's advance in pixels: the face's advance (a uint16 in font units) times the size (at most
   FONT_PX_MAX = 96) over the units per em, rounded half up, so at most 65535 * 96 = 6291360; the bound
   below 2^24 is what the glyph cache stores it in (three bytes). A screen coordinate (PxNat). *)
stadef GLYPH_ADVANCE_MAX = 16777215
typedef GlyphAdvance = [v:nat | v <= GLYPH_ADVANCE_MAX] int(v)

typedef gmet = @{
    ax = GlyphAdvance,
    bx = int,
    top = int,
    bw = int,
    bh = int,
    x0 = int,
    y0 = int,
    ok = Toggle
}

(* How heavy a glyph looks. A strong glyph is the same outline grown outward by a stroke of
   synthetic emboldening (data_font/raster/private/font_embolden.sats) before it is scanned: its
   ink widens on both sides of the regular one and stays centred on it, its advance does not
   change, and it has its own glyph cache entry and atlas cell. Nullary constructors only: the
   weight is an unboxed word inside the paint record and the cache key. *)
datatype TextWeight =
      WeightRegular
    | WeightStrong

(* The listing keeps 16 bytes per face in a Buf (at most SZ_MAX bytes), so a table of more than
   EMBEDDED_FONTS_MAX faces is not read (the count is 0). *)
stadef EMBEDDED_FONTS_MAX = 67108863

absviewtype Font = ptr

fun font_open(): Font
fun font_free(f: Font): void
(* A face reads no file: a face built into the program (an embedded reference) needs no
   request (font_face_need is None), a file face is the shell's answer to font_face_need
   (core_runtime/font_files.sats). A face file outside the accepted size window, missing or
   unreadable is not loaded (false). *)
fun font_face_need(path: string, primary: bool): Option_vt(Need(nk_file))
(* font_face_need with the window fixed: the primary face is read up to FACE_FILE_MAX_BYTES, any
   other face up to the read limit. The flag version stays for its caller in the shell. *)
fun font_face_need_primary(path: string): Option_vt(Need(nk_file))
fun font_face_need_fallback(path: string): Option_vt(Need(nk_file))

typedef FaceUse = @{
    used = bool,
    note = SfntNote,
    bind = SfntBind
}

fun font_use_face(f: !Font, path: string, file: Option_vt(Answer(nk_file))): FaceUse
fun font_use_fallback_face(f: !Font, path: string, file: Option_vt(Answer(nk_file))): FaceUse
fun font_use_symbol_face(f: !Font, path: string, file: Option_vt(Answer(nk_file))): FaceUse
fun font_use_emoji_face(f: !Font, path: string, file: Option_vt(Answer(nk_file))): FaceUse

(* Where a default primary face may come from, as the shell read it (ANTHRACITE_FONT,
   ANTHRACITE_PRIMARY_FONT): "" when the variable is not set. *)
typedef FontDefaultSources = @{
    font = string,
    primary = string
}

(* The first face that loads: sources.font, sources.primary, the build's embedded default,
   any other embedded face. false when none loads (the shell then asks fontconfig). *)
(* The build's default embedded face, then any other embedded face (the environment's faces
   are the shell's: core_runtime/font_files.sats font_load_default). *)
fun font_load_embedded_default(f: !Font): FaceUse
(* A fallback face (Arabic) is loaded: the shell asks fontconfig for one when not. *)
fun font_has_fallback(f: !Font): bool
fun font_has_ttf(f: !Font): Toggle
fun font_set_px(f: !Font, px: int): void

(* A pixel size: at most FONT_PX_MAX. The sizes a Font is set to come from font_set_px (8..80, the
   configured and zoomed size) and from the scaled draws (1..96); a size read back from outside the
   Font enters through font_set_px_val, which refuses one out of range. *)
stadef FONT_PX_MAX = 96
typedef FontPx = [n:nat | n <= FONT_PX_MAX] int(n)

fun font_get_px(f: !Font): FontPx
(* A size outside 0..FONT_PX_MAX is rejected visibly (event=font_set_px_val) and the stored size
   stays. *)
fun font_set_px_val(f: !Font, v: int): void
(* A size already in range. *)
fun font_set_px_of(f: !Font, v: FontPx): void
(* Line height and ascender in pixels, as the metric setters compute them from the size and the
   face's metrics: screen coordinates. *)
fun font_line_h(f: !Font): PxNat
fun font_asc(f: !Font): PxNat
fun font_tex(f: !Font): uint

(* The atlas is a square of FONT_ATLAS_SIDE pixels, fixed when the Font is opened (no writer of
   its size exists). *)
stadef FONT_ATLAS_SIDE = 1024

fun font_atlas_w(f: !Font): int(FONT_ATLAS_SIDE)
fun font_atlas_h(f: !Font): int(FONT_ATLAS_SIDE)
(* Lists the embedded faces in name order. paths holds "embedded:<name>" references,
   names the bare face names; meta has four words per face: path offset and bytes,
   name offset and bytes. *)
fun font_list_embedded(
    paths: &Buf >> _,
    names: &Buf >> _,
    meta: &Buf >> _,
    cnt: &int >> [n:nat | n <= EMBEDDED_FONTS_MAX] int(n)
): void
(* 1 when every self check passed, 0 otherwise. *)
fun font_selftest(r: !Rend): [r:int | r >= 0; r <= 1] int(r)
(* Which face files the Font was loaded from (0 = none yet). Appends copies of
   the primary and fallback paths (empty when unset). *)
fun font_source_id(f: !Font): [n:nat] int(n)
fun font_source_paths(f: !Font, primary: &Buf >> _, fallback: &Buf >> _): void
