(* Drawing with the processor in an X11 window. The window has the default visual of the screen. The rows
   of a frame that changed go from where they lie (gfx_cpu/frame_out.sats) into a picture in the server,
   and the window is filled from it in one request: it never shows part of a frame. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "flag.sats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/win.sats"
staload "win_x11/x11_surface.sats"
staload "win_x11/x11_picture.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_cpu/frame_out.sats"
staload "surf_cpu_x11/surf_state.sats"
staload "surf_cpu_x11/cpu_visual.sats"

(* ---- The visual and the surface ---- *)

fn visual_refused(reason: string, visual: DefaultVisual):<1> SurfaceChoice = let
    val () = println!(
        "event=platform_open status=rejected reason=",
        reason,
        " depth=",
        visual.depth,
        " red_mask=",
        visual.red,
        " green_mask=",
        visual.green,
        " blue_mask=",
        visual.blue
    )
in
    SurfaceNoVisual()
end

implement surface_choose(dpy, screen) = let
    val v = x11_default_visual(dpy, screen)
    val depth = v.depth
in
    case+ visual_fit(v.reading, depth, v.red, v.green, v.blue) of
    | VisualFits() => SurfaceChosen(CPU_CONFIG(), v.visual, depth)
    | VisualNotTrueColor() => visual_refused("visual_not_true_color", v)
    | VisualOtherDepth() => visual_refused("visual_depth_not_24_or_32", v)
    | VisualOtherColors() => visual_refused("visual_colors_not_rgb888", v)
end

implement surface_open(dpy, win, config) = let
    val+ ~CPU_CONFIG() = config
    val () = x11_shows_unanswered(dpy)
in
    SurfaceReady(CPU_SURFACE(Off, KeptNone()))
end

fn kept_free(dpy: ptr, kept: Kept):<1> void =
    case+ kept of
    | ~KeptNone() => ()
    | ~KeptFrame(picture) => x11_picture_free(dpy, picture)

implement surface_close(dpy, surface) = let
    val+ ~CPU_SURFACE(_, kept) = surface
in
    kept_free(dpy, kept)
end

implement surface_exposed(surface) = let
    val+ @CPU_SURFACE(exposed, _) = surface
    val () = exposed := On
in
    fold@(surface)
end

(* ---- The frame ---- *)

implement rend_open(p) = RendReady(render_over())

(* The picture that a frame of h rows of w pixels goes into. *)
datavtype FramePicture(w:int,h:int) =
    (* it has the frame that was presented last *)
    | PictureSame(w, h) of Picture(w, h)
    (* it has nothing yet *)
    | PictureNew(w, h) of Picture(w, h)

(* A new picture in the place of one of another size. *)
fn picture_instead{a,b:int}{w,h:pos | w <= PX_MAX; h <= PX_MAX}(
    dpy: ptr,
    win: ulint,
    old: Picture(a, b),
    w: int(w),
    h: int(h)
):<1> FramePicture(w, h) = let
    val () = x11_picture_free(dpy, old)
in
    PictureNew(x11_picture_make(dpy, win, w, h))
end

fn picture_for{w,h:pos | w <= PX_MAX; h <= PX_MAX}(
    dpy: ptr,
    win: ulint,
    kept: Kept,
    w: int(w),
    h: int(h)
):<1> FramePicture(w, h) =
    case+ kept of
    | ~KeptNone() => PictureNew(x11_picture_make(dpy, win, w, h))
    | ~KeptFrame(picture) => let
            val+ PICTURE(_, had_w, had_h) = picture
        in
            if had_w <> w then
                picture_instead(dpy, win, picture, w, h)
            else if had_h <> h then
                picture_instead(dpy, win, picture, w, h)
            else
                PictureSame(picture)
        end

(* The rows of the frame from y on that changed after an age go into the picture, each run of
   neighbouring ones as one image. The answer is where the last of them ends; ended when there is
   none. *)
fun changed_rows_put
    {l:addr}
    {c,w,h,n:int | n <= c; 4 * c <= I32_MAX}
    {y,e:nat | e <= y; y <= h}
    .<h-y>.
(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    dpy: ptr,
    picture: !Picture(w, h),
    first: ptr(l),
    after: AgeOfFrame,
    y: int(y),
    ended: int(e)
):<1> [z:nat | z <= h] int(z) = let
    val run = frame_changed(r, y, after)
    val y0 = run.first
    val y1 = run.last
in
    if y0 < y1 then let
        val () = x11_rows_put(size, pixels | dpy, picture, first, y0, y1)
    in
        changed_rows_put(size, pixels | r, dpy, picture, first, after, y1, y1)
    end else
        ended
end

(* The frame that is lent goes into the picture, which has it as it was at an age, and what changed of it on
   the window; with all, the rows that did not change too. *)
fn picture_shown{l:addr}{c,w,h,n:int | 0 < h; n <= c; 4 * c <= I32_MAX}(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    dpy: ptr,
    win: ulint,
    picture: !Picture(w, h),
    frame: Frame(l, w, h),
    after: AgeOfFrame,
    all: Toggle
):<1> void = let
    val run = frame_changed(r, 0, after)
    val y0 = run.first
    val y1 = changed_rows_put(size, pixels | r, dpy, picture, frame.pixels, after, 0, 0)
in
    if is_on(all) then
        x11_rows_show(dpy, win, picture, 0, frame.h)
    else if y0 < y1 then
        x11_rows_show(dpy, win, picture, y0, y1)
    else
        ()
end

(* The frame that is lent, on the window; the picture that has it now. *)
fn frame_shown
    {l:addr}
    {c,w,h,n:int | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; n <= c; 4 * c <= I32_MAX}
(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    dpy: ptr,
    win: ulint,
    frame: Frame(l, w, h),
    kept: Kept,
    exposed: Toggle
):<1> Kept =
    case+ picture_for(dpy, win, kept, frame.w, frame.h) of
    | ~PictureNew(picture) => let
            val () = picture_shown(size, pixels | r, dpy, win, picture, frame, frame_age_none(), On)
        in
            KeptFrame(picture)
        end
    | ~PictureSame(picture) => let
            val after = frame_presented_age(r)
            val () = picture_shown(size, pixels | r, dpy, win, picture, frame, after, exposed)
        in
            KeptFrame(picture)
        end

implement rend_present(r, p) = let
    val @(dpy, win) = x11_connection(p)
    val+ ~CPU_SURFACE(exposed, kept) = x11_surface_exchange(p, CPU_SURFACE(Off, KeptNone()))
    val (size, pixels | frame) = frame_lend(r)
    val kept = frame_shown(size, pixels | r, dpy, win, frame, kept, exposed)
    val () = frame_presented(r)
    val () = frame_return(pixels | r)
    val+ ~CPU_SURFACE(_, none) = x11_surface_exchange(p, CPU_SURFACE(Off, kept))
    val () = kept_free(dpy, none)
    val () = x11_flush(dpy)
in
    PresentedWell()
end
