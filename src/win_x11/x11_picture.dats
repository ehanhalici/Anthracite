(* The pictures of x11_picture.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win_x11/x11.sats"
staload "win_x11/x11_picture.sats"
#include "foundation/checked_ix.hats"
#include "win_x11/x11_status.hats"

(* ---- The visual ---- *)

fn reading_of{k:int}(kind: int(k)):<> PixelReading =
    if kind = TrueColor then
        PixelTrueColor()
    else
        PixelOther()

fn visual_told{d:int}(at: ptr, visual: &Visual, depth: int(d)):<> DefaultVisual =
    @{
        visual = at,
        reading = reading_of(visual.class),
        depth = depth,
        red = visual.red_mask,
        green = visual.green_mask,
        blue = visual.blue_mask
    }

implement x11_default_visual(dpy, screen) = let
    val depth = int_word(XDefaultDepth(dpy, screen))
    val (lent | at) = XDefaultVisual(dpy, screen)
in
    if ptr_is_null(at) then let
        prval None_v() = lent
    in
        @{visual = at, reading = PixelOther(), depth = depth, red = 0UL, green = 0UL, blue = 0UL}
    end else let
        prval Some_v(lent) = lent
        prval (visual, give_back) = lent
        val told = visual_told(at, !at, depth)
        prval () = give_back(visual)
    in
        told
    end
end

(* ---- A picture ---- *)

fn default_context(dpy: ptr):<!ref> ptr = XDefaultGC(dpy, XDefaultScreen(dpy))

implement x11_picture_make(dpy, win, w, h) = let
    val depth = XDefaultDepth(dpy, XDefaultScreen(dpy))
in
    PICTURE(
        XCreatePixmap(
            dpy,
            win,
            g1int2uint_int_uint(w),
            g1int2uint_int_uint(h),
            g0int2uint_int_uint(depth)
        ),
        w,
        h
    )
end

implement x11_picture_free(dpy, picture) = let
    val+ ~PICTURE(name, _, _) = picture
in
    x_done(int_word(XFreePixmap(dpy, name)))
end

(* The h rows of w pixels from first on as an image: whole words of 32 bits, the lowest byte first,
   nothing between the rows. *)
fn image_of{w,h:pos | w <= PX_MAX; h <= PX_MAX}{d:int}(
    image: &XImage? >> XImage,
    first: ptr,
    w: int(w),
    h: int(h),
    depth: int(d)
):<!wrt> void = let
    val () = image.width := w
    val () = image.height := h
    val () = image.xoffset := 0
    val () = image.format := ZPixmap
    val () = image.data := first
    val () = image.byte_order := LSBFirst
    val () = image.bitmap_unit := 32
    val () = image.bitmap_bit_order := LSBFirst
    val () = image.bitmap_pad := 32
    val () = image.depth := depth
    val () = image.bytes_per_line := 4 * w
    val () = image.bits_per_pixel := 32
    val () = image.red_mask := 0xFF0000UL
    val () = image.green_mask := 0xFF00UL
    val () = image.blue_mask := 0xFFUL
in
    image.obdata := the_null_ptr
end

implement x11_rows_put(size, pixels | dpy, into, first, y0, y1) = let
    val+ PICTURE(name, w, h) = into
    var image: XImage?
    val () = image_of(image, first, w, h, int_word(XDefaultDepth(dpy, XDefaultScreen(dpy))))
in
    if int_word(XInitImage(image)) = 0 then
        println!("event=window_image status=rejected width=", w, " height=", h)
    else
        x_done(int_word(XPutImage(
            size, pixels | dpy,
            name,
            default_context(dpy),
            image,
            0,
            y0,
            0,
            y0,
            g1int2uint_int_uint(w),
            g1int2uint_int_uint(y1 - y0)
        )))
end

implement x11_rows_show(dpy, win, from, y0, y1) = let
    val+ PICTURE(name, w, _) = from
in
    x_done(int_word(XCopyArea(
        dpy,
        name,
        win,
        default_context(dpy),
        0,
        y0,
        g1int2uint_int_uint(w),
        g1int2uint_int_uint(y1 - y0),
        0,
        y0
    )))
end

implement x11_shows_unanswered(dpy) =
    x_done(int_word(XSetGraphicsExposures(dpy, default_context(dpy), False)))

implement x11_flush(dpy) = x_done(int_word(XFlush(dpy)))
