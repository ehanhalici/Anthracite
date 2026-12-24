(* The textures of the renderer, by their names: a byte of coverage a texel (the font atlas), or a pixel a
   texel (a picture). *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_ink.sats"

(* What a texture holds, as a number no two contents share: a texture made and every write to one take
   the next number. A program that takes one every nanosecond runs out after five hundred years. *)
typedef TexStamp = ullint

(* A texture's name is the stamp it was made with; 0 is none. *)
typedef TexName = ullint

macdef TEX_NONE = 0ull

(* The textures one after another, the one used last in front: a line of text finds its atlas at once. *)
datavtype ShelfOf(int) =
    | SHELF_END(0) of ()
    | {k:nat}{w,h:pos | w <= PX_MAX; h <= PX_MAX}{n:nat | n <= SZ_MAX}{l:addr} SHELF_COVER(k
          + 1) of (
          MUL(h, w, n) | TexName,
          TexStamp,
          int(w),
          int(h),
          int(n),
          arrayptr(byte, l, n),
          ShelfOf(k)
      )
    | {k:nat}{w,h:pos | w <= PX_MAX; h <= PX_MAX}{n:nat | n <= PIXELS_MAX}{l:addr} SHELF_PICTURE(k
          + 1) of (
          MUL(h, w, n) | TexName,
          TexStamp,
          int(w),
          int(h),
          int(n),
          arrayptr(Pixel, l, n),
          ShelfOf(k)
      )

vtypedef Shelf = [k:nat] ShelfOf(k)

fun shelf_free(shelf: Shelf):<1> void
(* Puts the texture in front; false when none has the name. *)
fun shelf_raise(shelf: &Shelf >> _, name: TexName):<!wrt> bool
fun shelf_drop(shelf: &Shelf >> _, name: TexName):<1> void

(* What the texture in front is, for the pictures that name it. *)
datatype TexelKind =
    | TexelNone
    | TexelCover
    | TexelPicture

typedef TexFace = @{
    kind = TexelKind,
    w = PxPos,
    h = PxPos,
    stamp = TexStamp
}

fun shelf_front(shelf: !Shelf):<> TexFace

(* A texture of w x h with no coverage anywhere, in front. False when it is larger than any memory a
   program asks for (SZ_MAX bytes): then nothing is made. *)
fun shelf_add_cover(shelf: &Shelf >> _, name: TexName, w: PxPos, h: PxPos):<1> bool
(* A texture of the w x h pixels of an image file, rows top to bottom, in front. *)
fun shelf_add_picture{n,w,h,a:nat | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; 4 * a <= n}(
    pf: MUL(h, w, a) | shelf: &Shelf >> _,
    name: TexName,
    w: int(w),
    h: int(h),
    pixels: !BufN(n)
):<1> void
(* The w x h bytes from off on, whose rows are row bytes apart, go to (x, y) of the coverage of that
   name; what falls beside the texture is left out. *)
fun shelf_write_cover
    {n,o,w,h,row,skipped:nat |
        0 < w;
        w <= PX_MAX;
        0 < h;
        h <= PX_MAX;
        0 < row;
        row <= PX_MAX;
        o + skipped + w <= n
    }
(
    pf: MUL(h - 1, row, skipped) | shelf: &Shelf >> _,
    name: TexName,
    stamp: TexStamp,
    x: PxNat,
    y: PxNat,
    w: int(w),
    h: int(h),
    pixels: !BufN(n),
    row: int(row),
    off: int(o)
):<!wrt> void
