staload "mem.sats"
staload "core_render/render.sats"

absviewtype Image = ptr

fun img_open(): Image
fun img_free(im: Image): void
(* 1 when the file was decoded and stored, 0 when it could not be read or decoded (logged). *)
fun img_load(im: !Image, path: string): [r:nat | r <= 1] int(r)
fun img_load_at(im: !Image, path: string, file: string, line: int): [r:nat | r <= 1] int(r)
fun image_width(im: !Image): [w:nat] int(w)
fun image_height(im: !Image): [h:nat] int(h)
fun img_upload(im: !Image, r: !Rend): uint
(* 1 when the pixels were resampled to target_w x target_h, 0 for an empty image or a size below 1 (logged when negative). *)
fun img_resize(im: !Image, target_w: int, target_h: int): [r:nat | r <= 1] int(r)
(* 1 when every image self-test check passed, else 0. *)
fun img_selftest(fixture_root: string): [r:nat | r <= 1] int(r)
