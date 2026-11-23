#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Initial allocation policy; capacities are measured in bytes. *)
macdef INIT_FALLBACK_FONT_PBUF_INITIAL_BYTES = 512
(* Accepted size window of a font file, in bytes. *)
macdef FACE_FILE_MIN_BYTES = 12
macdef FACE_FILE_MAX_BYTES = 128000000


staload "mem.sats"
staload "os/fs_buf.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_embedded.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"



(* Validated primary and fallback face loading. *)
staload "data_font/resources/private/font_storage.sats"
staload "data_font/atlas/private/font_cache.sats"
staload "data_font/resources/private/font_metrics.sats"

fun install_face_metrics(f: !Font, info: SfntInfo): void = let
  val () = font_set_units(f,info.units)
  val () = font_set_ascender(f,info.ascender)
  val () = font_set_descender(f,info.descender)
  val () = font_set_line_gap(f,info.line_gap)
  val () = font_set_horizontal_metric_count(f,info.hmetrics)
  val () = font_set_glyph_count(f,info.glyphs)
in font_set_loca_fmt(f,toggle_of(info.long_loca)) end

(* A face is either an embedded reference or a file path. *)
fun open_face(path: string): SfntLoaded =
  if embedded_font_is_ref(path) then (
    case+ embedded_font_read(path) of
    | ~TextFileError(code) => RejectedSfnt(SfntIo(code))
    | ~TextFile(image) => sfnt_open_buffer(image)
  ) else sfnt_open(path)

fun face_size_acceptable(path: string): bool =
  if embedded_font_is_ref(path) then true
  else let val sz = fs_size(path) in igt(sz, FACE_FILE_MIN_BYTES) andalso ile(sz, FACE_FILE_MAX_BYTES) end

implement font_use_fallback_file(f,path) = case+ open_face(path) of
  | ~RejectedSfnt(error) => false
  | ~LoadedSfnt(face) => let
      val+ ~SfntFace(b,info) = face
      val () = install_fallback(f,b,info)
      val () = font_note_fallback_path(f,path)
      val () = clear_atlas(f)
      val () = clear_cache(f)
      val () = drop_tex(f)
    in true end

implement font_use_symbol_file(f,path) = case+ open_face(path) of
  | ~RejectedSfnt(error) => false
  | ~LoadedSfnt(face) => let
      val+ ~SfntFace(b,info) = face
      val () = install_symbol(f,b,info)
      val () = clear_atlas(f)
      val () = clear_cache(f)
      val () = drop_tex(f)
    in true end

implement font_use_emoji_file(f,path) = case+ open_face(path) of
  | ~RejectedSfnt(error) => false
  | ~LoadedSfnt(face) => let
      val+ ~SfntFace(b,info) = face
      val () = install_emoji(f,b,info)
      val () = clear_atlas(f)
      val () = clear_cache(f)
      val () = drop_tex(f)
    in true end

fun load_fallback_path(f: !Font, path: string): void =
  if font_use_fallback_file(f,path) then ()
  else println!("event=font_fallback status=unavailable")

fun init_fallback_font(f: !Font): void =
  if font_has_fb(f) then ()
  else let
    val pbuf = buf_make(INIT_FALLBACK_FONT_PBUF_INITIAL_BYTES)
    val ok = c_fc_arabic_font_buf(pbuf,512)
    val () = if igt(ok,0) then load_fallback_path(f,buf_cstr(pbuf)) else ()
    val () = buf_free(pbuf)
  in () end

fun fit_px_after_load(f: !Font): void = let
  val cur_px = font_get_px(f)
  val px_val = if cur_px >= 8 then cur_px else 18
  val () = font_set_px_val(f, 0)
in
  font_set_px(f, px_val)
end

fun commit_font(f: !Font, face: SfntFace): void = let
  val+ ~SfntFace(b,info) = face
  val () = put_file(f,b)
  val () = install_face_metrics(f,info)
  val () = install_face_tables(f,info)
  val () = store_ttf_metrics(f)
in fit_px_after_load(f); init_fallback_font(f) end

implement font_use_file(f, path) =
  if not(face_size_acceptable(path)) then false
  else case+ open_face(path) of
    | ~RejectedSfnt(error) => false
    | ~LoadedSfnt(face) => let val () = font_note_primary_path(f,path) val () = commit_font(f,face) in true end
