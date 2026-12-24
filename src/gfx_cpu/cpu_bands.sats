(* The frame in bands of rows, and what each holds. Drawing is written down first; every thing drawn
   goes into the digest of the bands it touches, and only a band whose digest is not that of the pixels
   in it is drawn again. Two bands with the same digest hold the same pixels: the digest is of 64 bits
   and covers all that reaches a pixel, in the order it is drawn. *)
staload "foundation/pixel.sats"

(* Less than a line of text, measured: with bands twice as high a changed line costs nearly three times
   the instructions, and with bands half as high every other frame costs more. *)
#define BAND_ROWS 16

typedef Digest = ullint

(* One more word in a digest: what is mixed in earlier and later never trades places. *)
fun{} digest_with(d: Digest, word: ullint):<> Digest
fun{} digest_with_uint(d: Digest, word: uint):<> Digest
fun{} digest_with_int{v:int}(d: Digest, word: int(v)):<> Digest

(* The number of a drawing of the frame: the first is 1. *)
typedef FrameAge = ullint

typedef Band = @{
    (* of what the frame being written down draws there *)
    wanted = Digest,
    (* of what the pixels hold *)
    held = Digest,
    (* the drawing that last changed the pixels *)
    since = FrameAge
}

(* The bands of h rows: k of them, the last one may be shorter. *)
stadef BANDS_OF(h:int,k:int) = BAND_ROWS * (k - 1) < h && h <= BAND_ROWS * k

datavtype Bands(h:int) =
    {k,m:pos | BANDS_OF(h,k); h <= PX_MAX; k <= m; m <= PX_MAX}{l:addr} BANDS(h) of (
        int(h),
        int(k),
        int(m),
        arrayptr(Band, l, m)
    )

fun bands_make():<1> Bands(1)
fun bands_free{h:pos}(bands: Bands(h)):<1> void
(* The bands of a frame of another height; nothing is known of its pixels. *)
fun bands_resize{h,g:pos | g <= PX_MAX}(bands: Bands(h), rows: int(g)):<1> Bands(g)
(* A new frame is written down: nothing is drawn in it yet. *)
fun bands_begin{h:pos}(bands: !Bands(h)):<!wrt> void
(* Something with that digest is drawn on the rows y0 .. y1, those of them the frame has. *)
fun bands_touch{h:pos}{y0,y1:nat | y1 <= PX_MAX}(
    bands: !Bands(h),
    y0: int(y0),
    y1: int(y1),
    d: Digest
):<!wrt> void
(* The pixels of every band are something else by now: no drawing counts as held. *)
fun bands_forget{h:pos}(bands: !Bands(h)):<!wrt> void
(* The digest of the whole frame as it is written down so far. *)
fun bands_digest{h:pos}(bands: !Bands(h)):<> Digest
(* The bands whose pixels are not what is written down count as changed by the drawing age, and as
   holding it: they are drawn right after. False when there is none. *)
fun bands_take{h:pos}(bands: !Bands(h), age: FrameAge):<!wrt> bool

(* The rows a .. b: the next run of bands from row y on that changed after a drawing; a = b when there
   is none. *)
typedef RowRun(y:int,h:int) = [a,b:int | y <= a; a <= b; b <= h] @{
    first = int(a),
    last = int(b)
}

fun bands_changed{h:pos}{y:nat | y <= h}(
    bands: !Bands(h),
    y: int(y),
    after: FrameAge
):<> RowRun(y, h)
