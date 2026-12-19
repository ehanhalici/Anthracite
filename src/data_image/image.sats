staload "mem.sats"
staload "core_render/render.sats"
staload "data_text/source/text_source.sats"
staload "data_image/img_common.sats"

(* Image files larger than this are not decoded (the reader is asked for at most this many bytes). *)
#define IMAGE_MAX_FILE_BYTES 33554432

absviewtype Image = ptr

fun img_open():<> Image
fun img_free(im: Image):<1> void
(* 1 when the file's bytes (as the reader delivered them) were decoded and stored, 0 when the
   read failed, the file is empty or above IMAGE_MAX_FILE_BYTES, or it does not decode (logged
   with path, which names the file and is never opened here). *)
fun img_load(im: !Image, path: string, input: TextFileResult):<1> [r:nat | r <= 1] int(r)
fun image_width(im: !Image):<> [w:nat | w <= IMAGE_SIDE_MAX] int(w)
fun image_height(im: !Image):<> [h:nat | h <= IMAGE_SIDE_MAX] int(h)
fun img_upload(im: !Image, r: !Rend):<1> uint
(* 1 when the pixels were resampled to target_w x target_h, 0 for an empty image or a size below 1 (logged when negative). *)
fun img_resize{w,h:int}(im: !Image, target_w: int(w), target_h: int(h)):<1> [r:nat | r <= 1] int(r)

(* The image self-test's findings: each check 1 (passed) or 0, and the samples of the first JPEG
   pixel (~1 when absent). The shell writes them on one line. *)
typedef ImageSelftest = @{
    png = int,
    bmp = int,
    jpg = int,
    resize = int,
    red = int,
    green = int,
    blue = int
}

fun img_selftest():<1> ImageSelftest
(* 1 when every image self-test check passed, else 0. *)
fun img_selftest_passed(t: ImageSelftest):<> [r:nat | r <= 1] int(r)
