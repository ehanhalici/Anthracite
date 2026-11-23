staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"

typedef gmet = @{
  ax= int, bx= int, top= int, bw= int, bh= int, x0= int, y0= int, ok= Toggle
}

absviewtype Font = ptr

fun font_open(): Font
fun font_free(f: Font): void
fun font_use_file(f: !Font, path: string): bool
fun font_use_fallback_file(f: !Font, path: string): bool
fun font_use_symbol_file(f: !Font, path: string): bool
fun font_use_emoji_file(f: !Font, path: string): bool
fun font_load_default(f: !Font): bool
fun font_has_ttf(f: !Font): Toggle
fun font_set_px(f: !Font, px: int): void
(* The pixel size: never negative (font_set_px_val rejects a negative one). *)
fun font_get_px(f: !Font): [n:nat] int(n)
(* A negative size is rejected visibly (event=font_set_px_val) and the stored size stays. *)
fun font_set_px_val(f: !Font, v: int): void
(* Line height and ascender in pixels, as stored by the metric setters: never negative. *)
fun font_line_h(f: !Font): [n:nat] int(n)
fun font_asc(f: !Font): [n:nat] int(n)
fun font_tex(f: !Font): uint
(* The atlas size in pixels, fixed when the Font is opened. *)
fun font_atlas_w(f: !Font): [n:nat] int(n)
fun font_atlas_h(f: !Font): [n:nat] int(n)
(* Lists the embedded faces in name order. paths holds "embedded:<name>" references,
   names the bare face names; meta has four words per face: path offset and bytes,
   name offset and bytes. *)
fun font_list_embedded(paths: &Buf >> _, names: &Buf >> _, meta: &Buf >> _, cnt: &int >> _): void
(* 1 when every self check passed, 0 otherwise. *)
fun font_selftest(r: !Rend): [r:int | r >= 0; r <= 1] int(r)
(* Which face files the Font was loaded from (0 = none yet). Appends copies of
   the primary and fallback paths (empty when unset). *)
fun font_source_id(f: !Font): [n:nat] int(n)
fun font_source_paths(f: !Font,primary: &Buf >> _,fallback: &Buf >> _): void
