staload "mem.sats"
staload "core_render/render.sats"
staload "data_text/source/text_source.sats"
staload "data_image/img_common.sats"

(* Image files larger than this are not decoded (the reader is asked for at most this many bytes). *)
#define IMAGE_MAX_FILE_BYTES 33554432

absviewtype Image = ptr

fun img_open():<> Image
fun img_free(im: Image):<1> void

(* What a load did: stored the decoded pixels, read nothing (the read failed, the file is empty or
   above IMAGE_MAX_FILE_BYTES), or had its bytes rejected by the decoder, with the decoder's own
   line (decode_reject_line) when it has one. Nothing is logged here: the shell logs it. *)
datatype ImageOutcome =
    | OutcomeStored of ()
    | OutcomeUnread of ()
    | OutcomeRejected of ()
    | OutcomeRejectedBmpHeader of ()
    | OutcomeRejectedPngStream of ()

(* The file's bytes, as the reader delivered them, decoded and stored (OutcomeStored), or why
   nothing was. *)
fun img_load(im: !Image, input: TextFileResult):<1> ImageOutcome
(* 1 when the loader holds an image (a load stored its pixels), else 0. *)
fun img_present(im: !Image):<> [r:nat | r <= 1] int(r)
fun image_width(im: !Image):<> [w:nat | w <= IMAGE_SIDE_MAX] int(w)
fun image_height(im: !Image):<> [h:nat | h <= IMAGE_SIDE_MAX] int(h)
fun img_upload(im: !Image, r: !Rend):<1> uint
(* 1 when the pixels were resampled to target_w x target_h, 0 for an empty image or a size below 1 (logged when negative). *)
fun img_resize{w,h:int}(im: !Image, target_w: int(w), target_h: int(h)):<1> [r:nat | r <= 1] int(r)

(* The image self-test's findings: each check 1 (passed) or 0, and the samples of the first JPEG
   pixel (~1 when absent). The shell writes them on one line. The outcomes of its four loads, in
   the order they were made (selftest.png, nonexistent.png, selftest.bmp, selftest.jpg), are
   logged by the shell before that line. *)
typedef SelftestCheck = natLte(1)
typedef SelftestSample = [v:int | ~1 <= v; v < 256] int(v)

typedef ImageSelftest = @{
    png = SelftestCheck,
    bmp = SelftestCheck,
    jpg = SelftestCheck,
    resize = SelftestCheck,
    red = SelftestSample,
    green = SelftestSample,
    blue = SelftestSample,
    png_load = ImageOutcome,
    missing_load = ImageOutcome,
    bmp_load = ImageOutcome,
    jpg_load = ImageOutcome
}

fun img_selftest():<1> ImageSelftest
(* 1 when every image self-test check passed, else 0. *)
fun img_selftest_passed(t: ImageSelftest):<> [r:nat | r <= 1] int(r)
