staload "mem.sats"
staload "core_render/render.sats"
staload "data_text/source/text_source.sats"

(* Image files larger than this are not decoded (the reader is asked for at most this many bytes). *)
#define IMAGE_MAX_FILE_BYTES 33554432

absviewtype Image = ptr

fun img_open(): Image
fun img_free(im: Image): void
(* 1 when the file's bytes (as the reader delivered them) were decoded and stored, 0 when the
   read failed, the file is empty or above IMAGE_MAX_FILE_BYTES, or it does not decode (logged
   with path, which names the file and is never opened here). *)
fun img_load(im: !Image, path: string, input: TextFileResult): [r:nat | r <= 1] int(r)
fun img_load_at(
    im: !Image,
    path: string,
    input: TextFileResult,
    file: string,
    line: int
): [r:nat | r <= 1] int(r)
fun image_width(im: !Image): [w:nat] int(w)
fun image_height(im: !Image): [h:nat] int(h)
fun img_upload(im: !Image, r: !Rend): uint
(* 1 when the pixels were resampled to target_w x target_h, 0 for an empty image or a size below 1 (logged when negative). *)
fun img_resize(im: !Image, target_w: int, target_h: int): [r:nat | r <= 1] int(r)
(* 1 when every image self-test check passed, else 0. *)
fun img_selftest(): [r:nat | r <= 1] int(r)
