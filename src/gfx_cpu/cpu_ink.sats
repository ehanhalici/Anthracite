(* The pixels of the frame and what laying a colour over one leaves: the result of OpenGL's blending
   (source alpha, one minus source alpha) in a buffer of eight bits a channel, rounded to the nearest.
   Whole numbers alone. The faces of a pixel are templates (cpu_ink.dats): they open inside the loops
   that use them, so the compiler works on many pixels at once.

   A level is a channel's value, 0 .. 255. A fine level is the same with sixteen more bits, 0 .. 255 *
   65536. A weight is a share, 0 .. 65536. *)

(* A pixel: the word 0xAARRGGBB, in memory the bytes blue, green, red, alpha. *)
typedef Pixel = uint

(* The most pixels a frame or a texture holds: SZ_MAX bytes. *)
stadef PIXELS_MAX = 268435455

macdef PIXELS_MAX_VALUE = 268435455

(* What is or-ed into every pixel that is written. PIXEL_SEAL makes the alpha of the finished frame 255.
   Under a capture still to come alpha stays what OpenGL keeps in its buffer, for the blur mixes by it. *)
macdef PIXEL_SEAL = 0xFF000000u
macdef PIXEL_OPEN = 0u

macdef PIXEL_WHITE = 0xFFFFFFFFu

(* A colour as the program names it (0xRRGGBBAA, foundation/palette.sats), as a pixel. *)
fun{} pixel_of_color(c: uint):<> Pixel
(* A pixel of an image file (the bytes red, green, blue, alpha in memory) as one of the frame. *)
fun{} pixel_of_rgba(word: uint):<> Pixel

(* A colour with its alpha worked out once for all the pixels it is laid over: what each channel adds,
   half a level for the rounding with it, and the weight the pixel below keeps. *)
typedef Ink = @{
    blue = uint,
    green = uint,
    red = uint,
    alpha = uint,
    keep = uint
}

(* The ink of a pixel, and of the fine levels of a colour and its alpha. *)
fun ink_of_pixel(p: Pixel):<> Ink
fun ink_of_fine(red: uint, green: uint, blue: uint, alpha: uint):<> Ink

(* A colour as four numbers from 0 to 1. *)
typedef Shares = @{
    red = double,
    green = double,
    blue = double,
    alpha = double
}

(* The shares of a pixel, and those between two of them. *)
fun shares_of_pixel(p: Pixel):<> Shares
fun shares_between(a: Shares, b: Shares, t: double):<> Shares
(* The first three shares multiplied by the alpha, and the ink of such a colour. *)
fun shares_multiplied(c: Shares):<> Shares
fun ink_of_shares(c: Shares):<> Ink
(* Whether the ink hides what is below it, and the pixel it leaves then; whether it leaves all as it is. *)
fun{} ink_hides(k: Ink):<> bool
fun{} ink_is_clear(k: Ink):<> bool
fun{} ink_pixel(k: Ink):<> Pixel

fun{} over_ink(below: Pixel, k: Ink, seal: uint):<> Pixel
(* An opaque colour (its red and blue, and its green, in their places) through a coverage of 0 .. 255. *)
fun{} over_cover(below: Pixel, red_blue: uint, green: uint, cover: uint, seal: uint):<> Pixel
(* A colour, by the levels of its channels, with a weight. *)
fun{} over_weight(
    below: Pixel,
    red: uint,
    green: uint,
    blue: uint,
    weight: uint,
    seal: uint
):<> Pixel
(* The weight of an alpha of 0 .. 255 times a coverage of 0 .. 255. *)
fun{} weight_of(alpha: uint, cover: uint):<> uint
