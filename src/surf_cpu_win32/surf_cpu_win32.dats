(* Drawing with the processor in a window of Windows. The rows of a frame that changed go from where they lie
   (gfx_cpu/frame_out.sats) into the frame that is kept here, and from there to the window in one call. The kept frame is
   what the window is shown from while the program cannot draw: when Windows asks for the window again, and while the user
   drags its edge.

   The pixels are handed over with each call. A picture of Windows' own (CreateDIBSection, BitBlt) takes as much memory and
   as many copies, and twice as long: 0.11 ms for a whole frame of 1100 x 720 against 0.06 ms, 0.013 ms for 64 rows of it
   against 0.008 ms (medians of 600, Wine 11). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/win.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_cpu/frame_out.sats"
staload "win_win32/w32_surface.sats"
staload "surf_cpu_win32/frame_rows.sats"
staload "surf_cpu_win32/gdi_c.sats"
staload "surf_cpu_win32/surf_state.sats"
#include "mem_array.hats"
#include "foundation/checked_ix.hats"

(* The status of a call whose failure changes nothing here. *)
fn gdi_done{v:int}(answer: int(v)):<> void = (* the frame after it shows what this one did not *)
    seen_int(answer)

(* ---- The picture ---- *)

fn picture_info{w,h:pos | w <= PX_MAX; h <= PX_MAX}(
    w: int(w),
    h: int(h)
):<!wrt> PictureInfo(w, h) = let
    var info: PictureInfo(w, h)?
    val () = info.bmiHeader.biSize := 40u
    val () = info.bmiHeader.biWidth := w
    val () = info.bmiHeader.biHeight := ~h
    val () = info.bmiHeader.biPlanes := g0int2uint_int_usint(1)
    val () = info.bmiHeader.biBitCount := g0int2uint_int_usint(32)
    val () = info.bmiHeader.biCompression := BI_RGB
    val () = info.bmiHeader.biSizeImage := 0u
    val () = info.bmiHeader.biXPelsPerMeter := 0
    val () = info.bmiHeader.biYPelsPerMeter := 0
    val () = info.bmiHeader.biClrUsed := 0u
    val () = info.bmiHeader.biClrImportant := 0u
in
    info
end

fn kept_free(kept: Kept):<1> void =
    case+ kept of
    | ~KeptNone() => ()
    | ~KeptFrame(_, pixels, gc | at, _, _, n) => mem_array_ptr_free<uint>(pixels, gc | at, i2sz(n))

(* Room for a frame of that size, its pixels all 0. *)
fn kept_make{w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= FRAME_PIXELS_MAX}(
    size: MUL(h, w, n) | w: int(w),
    h: int(h)
):<1> Kept = let
    val (whole | n) = frame_row(size | h, w)
    prval () = mul_isfun(size, whole)
    val (pixels, gc | at) = mem_array_ptr_alloc<uint>(i2sz(n))
    val () = array_initize_elt<uint>(!at, i2sz(n), 0u)
in
    KeptFrame(size, pixels, gc | at, w, h, n)
end

(* ---- The surface ---- *)

implement surface_open(window, w, h) = let
    val (held | c) = GetDC(window)
in
    if ptr_is_null(c) then let
        prval None_v() = held
        val () = println!("event=platform_open status=rejected reason=no_device_context")
    in
        SurfaceRefused()
    end else let
        prval Some_v(held) = held
        (* a stretched frame takes pixels as they are: mixing them is slow, and it is gone in a moment *)
        val () = gdi_done(int_word(SetStretchBltMode(held | c, COLORONCOLOR)))
    in
        SurfaceReady(CPU_SURFACE(held | c, KeptNone()))
    end
end

implement surface_close(window, surface) =
    case+ surface of
    | ~CPU_SURFACE_OUT() => ()
    | ~CPU_SURFACE(held | c, kept) => let
            val () = kept_free(kept)
        in
            gdi_done(int_word(ReleaseDC(held | window, c)))
        end

implement surface_bytes(surface) =
    case+ surface of
    | CPU_SURFACE_OUT() => 0
    | CPU_SURFACE(_ | _, kept) => (
            case+ kept of
            | KeptNone() => 0
            | KeptFrame(_, _, _ | _, _, _, n) => 4 * n
        )

(* The kept frame on an area of that size. *)
fn kept_shown{c:agz}{w,h:int}(
    held: !ContextHeld(c) | c: ptr(c),
    kept: !Kept,
    w: int(w),
    h: int(h)
):<!ref,!wrt> void =
    case+ kept of
    | KeptNone() => ()
    | @KeptFrame(size, pixels, _ | at, had_w, had_h, _) => let
            var info = picture_info(had_w, had_h)
            val () = gdi_done(int_word(StretchDIBits(
                held, size, pixels | c,
                0,
                0,
                w,
                h,
                0,
                0,
                had_w,
                had_h,
                at,
                info,
                DIB_RGB_COLORS,
                SRCCOPY
            )))
            prval () = fold@(kept)
        in
            gdi_done(int_word(GdiFlush()))
        end

implement surface_exposed(window, surface) =
    case+ surface of
    | CPU_SURFACE_OUT() => ()
    | CPU_SURFACE(held | c, kept) => let
            var area: Area
            val () = area.left := 0
            val () = area.top := 0
            val () = area.right := 0
            val () = area.bottom := 0
        in
            if int_word(GetClientRect(window, area)) = 0 then
                ()
            else
                kept_shown(held | c, kept, area.right, area.bottom)
        end

(* ---- The frame ---- *)

implement rend_open(p) = RendReady(render_over())

(* The rows y0 .. y1 of the kept frame at their place in the window. *)
fn rows_shown
    {c:agz}
    {l:addr}
    {w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= FRAME_PIXELS_MAX}
    {y0,y1:nat | y0 < y1; y1 <= h}
(
    held: !ContextHeld(c), size: MUL(h, w, n), pixels: !array_v(uint, l, n) | c: ptr(c),
    l: ptr(l),
    w: int(w),
    y0: int(y0),
    y1: int(y1)
):<!ref,!wrt> void = let
    val [b:int] (before | b) = frame_row(size | y0, w)
    val [e:int] (upto | e) = frame_row(size | y1, w)
    prval run = mul_make{y1 - y0,w}()
    prval () = mul_pos_pos_pos(run)
    prval () = mul_isfun(mul_distribute2(before, run), upto)
    val tall = y1 - y0
    var info = picture_info(w, tall)
    prval (front, rest) = array_v_split{uint}{l}{n}{b}(pixels)

    stadef at = l + b * sizeof(uint)

    prval (middle, back) = array_v_split{uint}{at}{n - b}{e - b}(rest)
    val () = gdi_done(int_word(SetDIBitsToDevice(
        held, run, middle | c,
        0,
        y0,
        g1int2uint_int_uint(w),
        g1int2uint_int_uint(tall),
        0,
        0,
        0u,
        g1int2uint_int_uint(tall),
        ptr_add<uint>(l, b),
        info,
        DIB_RGB_COLORS
    )))
    prval () =
        pixels := array_v_unsplit{uint}{l}{b,n - b}(
            front,
            array_v_unsplit{uint}{at}{e - b,n - e}(middle, back)
        )
in
    gdi_done(int_word(GdiFlush()))
end

(* The rows that changed after the age go into the kept frame, and what is between the first and the last of them from
   there to the window. *)
fn frame_told{c:agz}{l:addr}{k,w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= k; k <= FRAME_PIXELS_MAX}(
    held: !ContextHeld(c), size: MUL(h, w, n), pixels: !array_v(uint, l, k) | c: ptr(c),
    r: !RendLent(l, k, h),
    kept: !Kept,
    frame: Frame(l, w, h),
    after: AgeOfFrame
):<!ref,!wrt> void =
    case+ kept of
    | KeptNone() => ()
    | @KeptFrame(had, kept_pixels, _ | at, had_w, had_h, _) =>
        if had_w <> frame.w then
            fold@(kept)
        else if had_h <> frame.h then
            fold@(kept)
        else let
            prval () = mul_isfun(had, size)
            val rows = changed_rows_written(size, pixels | r, frame, !at, after)
            val () =
                if rows.first < rows.last then
                    rows_shown(held, size, kept_pixels | c, at, frame.w, rows.first, rows.last)
                else
                    ()
            val () = frame_presented(r)
        in
            fold@(kept)
        end

(* Whether the kept frame has the size of this one. *)
fn is_of_size{w,h:int}(kept: !Kept, w: int(w), h: int(h)):<> bool =
    case+ kept of
    | KeptNone() => false
    | KeptFrame(_, _, _ | _, had_w, had_h, _) => had_w = w andalso had_h = h

(* What is kept once the frame is shown. *)
fn frame_shown
    {c:agz}
    {l:addr}
    {k,w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= k; k <= FRAME_PIXELS_MAX}
(
    held: !ContextHeld(c), size: MUL(h, w, n), pixels: !array_v(uint, l, k) | c: ptr(c),
    r: !RendLent(l, k, h),
    kept: Kept,
    frame: Frame(l, w, h)
):<1> Kept =
    if is_of_size(kept, frame.w, frame.h) then let
        val () = frame_told(held, size, pixels | c, r, kept, frame, frame_presented_age(r))
    in
        kept
    end else let
        val () = kept_free(kept)
        val kept = kept_make(size | frame.w, frame.h)
        val () = frame_told(held, size, pixels | c, r, kept, frame, frame_age_none())
    in
        kept
    end

fn surface_with{l:addr}{k,w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= k; k <= FRAME_PIXELS_MAX}(
    size: MUL(h, w, n), pixels: !array_v(uint, l, k) | r: !RendLent(l, k, h),
    surface: Surface,
    frame: Frame(l, w, h)
):<1> Surface =
    case+ surface of
    | ~CPU_SURFACE_OUT() => CPU_SURFACE_OUT()
    | ~CPU_SURFACE(held | c, kept) => let
            val kept = frame_shown(held, size, pixels | c, r, kept, frame)
        in
            CPU_SURFACE(held | c, kept)
        end

(* The surface of the window is out of it while the frame is shown: nothing here runs the window function, which alone
   would ask for it. *)
implement rend_present(r, p) = let
    val (size, pixels | frame) = frame_lend(r)
    val surface = w32_surface_exchange(p, CPU_SURFACE_OUT())
    val surface = surface_with(size, pixels | r, surface, frame)
    val out = w32_surface_exchange(p, surface)
    val () = surface_close(w32_window(p), out)
    val () = frame_return(pixels | r)
in
    PresentedWell()
end
