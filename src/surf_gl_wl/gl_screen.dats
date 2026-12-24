(* The surfaces of gl_screen.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "os_posix/descriptor.sats"
staload "win_wl/wl_surface.sats"
staload "surf_gl_wl/card_node.sats"
staload "surf_gl_wl/card_places.sats"
staload "surf_gl_wl/egl.sats"
staload "surf_gl_wl/gbm.sats"
staload "surf_gl_wl/gl_screen.sats"
staload "surf_gl_wl/surf_state.sats"
#include "foundation/checked_ix.hats"

(* ---- One surface ---- *)

(* A surface of the card, its pixels lying in one of the ways told, or as the driver likes. *)
fn surface_make{l:agz}{d,n:int}(
    held: !GbmDevice(l, d, n) >> GbmDevice(l, d, m) | device: ptr(l),
    layouts: !Layouts,
    w: PxPos,
    h: PxPos
):<!wrt> #[s:agez; m:int | is_made(s,n,m)] (
    option_v(GbmSurface(s, l, 0, false), s > null) | ptr(s)
) = let
    val+ LAYOUTS(modifiers, _ | at, count) = layouts
    val w = g1int2uint_int_uint(w)
    val h = g1int2uint_int_uint(h)
in
    if count > 0 then
        gbm_surface_create_with_modifiers2(
            held | device,
            w,
            h,
            GBM_FORMAT_ARGB8888,
            !at,
            g1int2uint_int_uint(count),
            GBM_BO_USE_RENDERING
        )
    else
        gbm_surface_create(held | device, w, h, GBM_FORMAT_ARGB8888, GBM_BO_USE_RENDERING)
end

implement screen_make(device, display | card, layouts, w, h) = let
    val (surface_made | s) = surface_make(device | card.device, layouts, w, h)
in
    if ptr_isnot_null(s) then let
        prval Some_v(surface) = surface_made
        val (drawing_made | e) = eglCreatePlatformWindowSurface(
            display, surface | card.display,
            card.config,
            s,
            the_null_ptr
        )
    in
        if ptr_isnot_null(e) then let
            prval Some_v(drawing) = drawing_made
        in
            ScreenMade(SCREEN(surface, drawing | s, e, FramesNone()))
        end else let
            prval None_v() = drawing_made
            val () = gbm_surface_destroy(device, surface | s)
        in
            ScreenNotMade()
        end
    end else let
        prval None_v() = surface_made
    in
        ScreenNotMade()
    end
end

(* ---- Buffers that come back ---- *)

(* What the compositor still reads of old goes to kept; the other buffers of old go back to the surface, which
   has m of them locked then. *)
fun frames_sorted{s,l:agz}{i,j:nat} .<i>. (
    held: !GbmSurface(s, l, i + j, true) >> GbmSurface(s, l, m, true) | s: ptr(s),
    old: Frames(s, i),
    kept: Frames(s, j),
    shown: PlacesShown
):<!wrt> #[m:nat | m <= i + j] Frames(s, m) =
    case+ old of
    | ~FramesNone() => kept
    | ~FramesMore(buffer | bo, place, rest) =>
        if place_is_shown(shown, place) then
            frames_sorted(held | s, rest, FramesMore(buffer | bo, place, kept), shown)
        else let
            val () = gbm_surface_release_buffer(held, buffer | s, bo)
        in
            frames_sorted(held | s, rest, kept, shown)
        end

implement screen_returned(screen, shown) = let
    val+ @SCREEN(surface, drawing | s, e, frames) = screen
    val () = frames := frames_sorted(surface | s, frames, FramesNone(), shown)
    prval () = fold@(screen)
in
end

fun frames_free{s,l:agz}{k:nat} .<k>. (
    held: !GbmSurface(s, l, k, true) >> GbmSurface(s, l, 0, true) | s: ptr(s),
    frames: Frames(s, k)
):<!wrt> void =
    case+ frames of
    | ~FramesNone() => ()
    | ~FramesMore(buffer | bo, _, rest) => let
            val () = gbm_surface_release_buffer(held, buffer | s, bo)
        in
            frames_free(held | s, rest)
        end

implement screen_free(device, display | card, screen) = let
    val+ ~SCREEN(surface, drawing | s, e, frames) = screen
    val () = frames_free(surface | s, frames)
    (* no action: a surface that is there and not current goes *)
    val _ = eglDestroySurface(display, surface, drawing | card.display, e)
in
    gbm_surface_destroy(device, surface | s)
end

(* ---- The surfaces of earlier sizes ---- *)

(* The frames there are, and n more. *)
fun frames_count{s:addr}{k,n:nat | k + n <= FRAMES_OUT_MAX} .<k>. (
    frames: !Frames(s, k),
    n: int(n)
):<> int(k + n) =
    case+ frames of
    | FramesNone() => n
    | FramesMore(_ | _, _, rest) => frames_count(rest, n + 1)

implement screen_count(screen) = let
    val+ SCREEN(_, _ | _, _, frames) = screen
in
    frames_count(frames, 0)
end

(* The surfaces of old that the compositor has a frame of go to kept, and the others go. *)
fun retired_sorted{l,p:agz}{d,b,o:int}{i,j:nat} .<i>. (
    device: !GbmDevice(l, d, b + i + j) >> GbmDevice(l, d, b + m), display: !EglDisplay(
        p,
        l,
        o + i + j
    ) >> EglDisplay(p, l, o + m) | card: Card(l, p),
    old: Retired(l, p, i),
    kept: Retired(l, p, j),
    shown: PlacesShown
):<!wrt> #[m:nat | m <= i + j] Retired(l, p, m) =
    case+ old of
    | ~RetiredNone() => kept
    | ~RetiredMore(screen, rest) => let
            val () = screen_returned(screen, shown)
        in
            if screen_count(screen) > 0 then
                retired_sorted{l,p}{d,b,o}(
                    device, display | card,
                    rest,
                    RetiredMore(screen, kept),
                    shown
                )
            else let
                val () = screen_free(device, display | card, screen)
            in
                retired_sorted{l,p}{d,b,o}(device, display | card, rest, kept, shown)
            end
        end

implement retired_returned{l,p}{d,b,o}{n}(device, display | card, retired, shown) =
    retired := retired_sorted{l,p}{d,b,o}(device, display | card, retired, RetiredNone(), shown)

fun retired_gone{l,p:agz}{d,b,o:int}{n:nat} .<n>. (
    device: !GbmDevice(l, d, b + n) >> GbmDevice(l, d, b), display: !EglDisplay(
        p,
        l,
        o + n
    ) >> EglDisplay(p, l, o) | card: Card(l, p),
    retired: Retired(l, p, n)
):<!wrt> void =
    case+ retired of
    | ~RetiredNone() => ()
    | ~RetiredMore(screen, rest) => let
            val () = screen_free(device, display | card, screen)
        in
            retired_gone{l,p}{d,b,o}(device, display | card, rest)
        end

implement retired_free{l,p}{d,b,o}{n}(device, display | card, retired) =
    retired_gone{l,p}{d,b,o}(device, display | card, retired)

(* The surfaces there are, and m more. *)
fun retired_counted{l,p:addr}{n,m:nat | n + m <= FRAME_PLACES} .<n>. (
    retired: !Retired(l, p, n),
    m: int(m)
):<> int(n + m) =
    case+ retired of
    | RetiredNone() => m
    | RetiredMore(_, rest) => retired_counted(rest, m + 1)

implement retired_count(retired) = retired_counted(retired, 0)

(* ---- A frame ---- *)

(* What the driver tells in an unsigned word: ~1 when it is more than a buffer can have. *)
fn word_told(word: uint):<> [v:int | ~1 <= v; v <= I32_MAX] int(v) = let
    val v = int_word(g0uint2int_uint_int(word))
in
    if v < 0 then ~1 else v
end

(* The modifier the compositor is told. *)
fn layout_told{b,s:agz}(held: !GbmBuffer(b, s) | bo: ptr(b), layouts: !Layouts):<!wrt> Wide = let
    val+ LAYOUTS(_, _ | _, count) = layouts
in
    if count > 0 then
        gbm_bo_get_modifier(held | bo)
    else
        MODIFIER_UNSAID
end

(* What the compositor is to know of a locked buffer. *)
fn buffer_told{b,s:agz}(
    held: !GbmBuffer(b, s) | bo: ptr(b),
    layouts: !Layouts,
    w: PxPos,
    h: PxPos
):<!wrt> FrameTaking = let
    val planes = int_word(gbm_bo_get_plane_count(held | bo))
    val first = word_told(gbm_bo_get_offset(held | bo, 0))
    val stride = word_told(gbm_bo_get_stride(held | bo))
in
    if planes <> 1 then
        FrameStuck("more_than_one_plane")
    else if first < 0 then
        FrameStuck("offset_out_of_range")
    else if stride < 0 then
        FrameStuck("stride_out_of_range")
    else let
        val modifier = layout_told(held | bo, layouts)
        prval given = unit_v()
        val fd = gbm_bo_get_fd(held, given | bo)
    in
        if fd >= 0 then let
            prval Some_v(given) = given
        in
            FrameTaken(
                given | fd,
                @{
                    w = w,
                    h = h,
                    first = first,
                    stride = stride,
                    format = GBM_FORMAT_XRGB8888,
                    modifier = modifier
                }
            )
        end else let
            prval None_v() = given
        in
            FrameStuck("no_descriptor")
        end
    end
end

implement frame_take(display | card, screen, layouts, place, w, h) = let
    val+ @SCREEN(surface, drawing | s, e, frames) = screen
    val out = frames_count(frames, 0)
in
    if out >= FRAMES_OUT_MAX then let
        prval () = fold@(screen)
    in
        FrameKept()
    end else let
        prval frame = unit_v()
        val r = gbm_surface_has_free_buffers(surface, frame | s)
    in
        if r = 0 then let
            prval None_v() = frame
            prval () = fold@(screen)
        in
            FrameKept()
        end else let
            prval Some_v(frame) = frame
            val swapped = eglSwapBuffers(display, drawing, frame | card.display, e)
        in
            if swapped = 0u then let
                prval None_v() = frame
                prval () = fold@(screen)
            in
                FrameStuck("swap_failed")
            end else let
                prval Some_v(given) = frame
                val (locked | bo) = gbm_surface_lock_front_buffer(surface, given | s)
            in
                if ptr_isnot_null(bo) then let
                    prval Some_v(locked) = locked
                    val told = buffer_told(locked | bo, layouts, w, h)
                    val () = frames := FramesMore(locked | bo, place, frames)
                    prval () = fold@(screen)
                in
                    told
                end else let
                    prval None_v() = locked
                    prval () = fold@(screen)
                in
                    FrameStuck("lock_failed")
                end
            end
        end
    end
end
