(* The order in which the things of the graphics card are used and end (surf_gl_wl/gbm.sats, surf_gl_wl/egl.sats).
   As it stands this file is accepted: a frame is drawn, given, locked and given back, and everything ends, the
   last first. With one step left out, twice, or too early it is not. The cases are the names given to patsopt
   with -DATS (expect_frame_order.cmake). *)
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "os_posix/descriptor.sats"
staload "surf_gl_wl/egl.sats"
staload "surf_gl_wl/gbm.sats"
staload "surf_gl_wl/surf_state.sats"

(* Everything ends: nothing draws and no buffer is locked. *)
fn all_ended{l,p,c,s,e:agz}{d:nat}(
    device: GbmDevice(l, d, 2), display: EglDisplay(p, l, 2), context: EglContext(c, p, true),
    surface: GbmSurface(s, l, 0, true), drawing: EglSurface(e, s, p, true) | l: ptr(l),
    p: ptr(p),
    c: ptr(c),
    s: ptr(s),
    e: ptr(e),
    d: int(d)
):<1> void = let
    prval device = device
    prval display = display
    prval context = context
    prval surface = surface
    prval drawing = drawing
#if defined(SURFACE_CURRENT)
#then
    val _ = eglDestroySurface(display, surface, drawing | p, e)
#else
#endif
#if defined(CONTEXT_CURRENT)
#then
    val _ = eglDestroyContext(display, context | p, c)
#else
#endif
    val _ = egl_end(display, context, drawing | p, the_null_ptr, the_null_ptr, the_null_ptr)
#if defined(SURFACE_UNDER_ANOTHER)
#then
    val () = gbm_surface_destroy(device, surface | s)
#else
#endif
    val _ = eglDestroySurface(display, surface, drawing | p, e)
    val () = gbm_surface_destroy(device, surface | s)
    val _ = eglDestroyContext(display, context | p, c)
    val _ = eglTerminate(device, display | p)
    val (held | ()) = gbm_device_destroy(device | l)
    val _ = os_close(held | d)
#if defined(CLOSED_TWICE)
#then
    val _ = os_close(held | d)
#else
#endif
in
end

(* A frame, where k others are out. *)
fn frame_given{p,l,s,e:agz}{n:int}{k:nat | k < FRAMES_OUT_MAX}(
    display: !EglDisplay(p, l, n), surface: !GbmSurface(s, l, k, true), drawing: !EglSurface(
        e,
        s,
        p,
        true
    ) | p: ptr(p),
    s: ptr(s),
    e: ptr(e)
):<1> void = let
    prval frame = unit_v()
    val r = gbm_surface_has_free_buffers(surface, frame | s)
in
    if r = 0 then let
        prval None_v() = frame
    in
    end else let
        prval Some_v(frame) = frame
        val swapped = eglSwapBuffers(display, drawing, frame | p, e)
#if defined(SWAPPED_TWICE)
#then
        val swapped = eglSwapBuffers(display, drawing, frame | p, e)
#else
#endif
    in
        if swapped = 0u then let
            prval None_v() = frame
        in
        end else let
            prval Some_v(given) = frame
            val (locked | bo) = gbm_surface_lock_front_buffer(surface, given | s)
#if defined(LOCKED_TWICE)
#then
            val (again | bo2) = gbm_surface_lock_front_buffer(surface, given | s)
#else
#endif
        in
            if ptr_isnot_null(bo) then let
                prval Some_v(locked) = locked
#if defined(NEVER_RETURNED)
#then
#else
                val () = gbm_surface_release_buffer(surface, locked | s, bo)
#endif
#if defined(RETURNED_TWICE)
#then
                val () = gbm_surface_release_buffer(surface, locked | s, bo)
#else
#endif
            in
            end else let
                prval None_v() = locked
            in
            end
        end
    end
end

#if defined(ONE_TOO_MANY)
#then
fn frame_beyond{p,l,s,e:agz}{n:int}(
    display: !EglDisplay(p, l, n), surface: !GbmSurface(s, l, FRAMES_OUT_MAX, true),
    drawing: !EglSurface(e, s, p, true) | p: ptr(p),
    s: ptr(s),
    e: ptr(e)
):<1> void = frame_given(display, surface, drawing | p, s, e)

#else
#endif

#if defined(SURFACE_WITH_FRAMES)
#then
fn ended_with_frame{l,p,c,s,e:agz}{d:nat}(
    device: GbmDevice(l, d, 2), display: EglDisplay(p, l, 2), context: EglContext(c, p, true),
    surface: GbmSurface(s, l, 1, true), drawing: EglSurface(e, s, p, true) | l: ptr(l),
    p: ptr(p),
    c: ptr(c),
    s: ptr(s),
    e: ptr(e),
    d: int(d)
):<1> void = all_ended(device, display, context, surface, drawing | l, p, c, s, e, d)

#else
#endif

#if defined(DISPLAY_IN_USE)
#then
fn display_ended{l,p:agz}{d:nat}(
    device: !GbmDevice(l, d, 1) >> GbmDevice(l, d, 0), display: EglDisplay(p, l, 1) | p: ptr(p)
):<1> void = let
    val _ = eglTerminate(device, display | p)
in
end

#else
#endif

#if defined(DEVICE_IN_USE)
#then
fn device_ended{l:agz}{d:nat}(device: GbmDevice(l, d, 1) | l: ptr(l)):<1>(FdHeld(d) | void) =
    gbm_device_destroy(device | l)

#else
#endif

(* The descriptor is the device's until the device is gone. *)
fn device_tried{d:nat}(held: FdHeld(d) | d: int(d)):<1> void = let
    val (made | l) = gbm_create_device(held | d)
in
    if ptr_isnot_null(l) then let
        prval DeviceMade(device) = made
#if defined(CLOSED_UNDER_DEVICE)
#then
        val _ = os_close(held | d)
#else
#endif
        val (held | ()) = gbm_device_destroy(device | l)
        val _ = os_close(held | d)
    in
    end else let
        prval DeviceNotMade(held) = made
        val _ = os_close(held | d)
    in
    end
end
