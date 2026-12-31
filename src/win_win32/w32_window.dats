(* The Windows window: win/win.sats over user32. What Windows tells it is read in w32_proc.dats, its events are taken in
   w32_input.dats, its selections in w32_clipboard.dats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "flag.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "os/stop_signal.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "os_win/wide.sats"
staload "win/event_ring.sats"
staload "win_win32/w32_message.sats"
staload "win_win32/w32_proc.sats"
staload "win_win32/w32_surface.sats"
staload "win_win32/win_state.sats"
staload "win_win32/window_c.sats"
#include "foundation/checked_ix.hats"
#include "win_win32/w32_status.hats"

(* ---- Opening ---- *)

(* A pixel of the window is one of the screen. Without this Windows would draw the window larger by itself, unsharp. *)
fn pixels_as_they_are():<1> void =
    if int_word(SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)) = 0 then
        println!("event=platform_open status=degraded reason=dpi_awareness_not_set")
    else
        ()

fn refused(reason: string, fault: PlatFault):<1> PlatOpening = let
    val () =
        println!("event=platform_open status=rejected reason=", reason, " error=", GetLastError())
in
    PlatRefused(fault)
end

(* The class says what function the window has; the window is painted whole when its size changes, and never by Windows. *)
fn class_registered(module: ptr, class: !Wide):<!ref,!wrt> bool = let
    (* a pointer in C, which the field takes for the function Windows asks for *)
    var function: WindowFunction = window_function
    var it: WindowClass?
    val () = it.cbSize := u_of(sz2i(sizeof<WindowClass>))
    val () = it.style := CS_OWNDC lor CS_HREDRAW lor CS_VREDRAW
    val () = it.lpfnWndProc := function
    val () = it.cbClsExtra := 0
    val () = it.cbWndExtra := 0
    val () = it.hInstance := module
    val () = it.hIcon := LoadIconW(module, PROGRAM_ICON)
    val () = it.hCursor := LoadCursorW(the_null_ptr, IDC_ARROW)
    val () = it.hbrBackground := the_null_ptr
    val () = it.lpszMenuName := the_null_ptr
    val () = it.lpszClassName := wide_ptr(class)
    (* Windows takes the small one from the same icon *)
    val () = it.hIconSm := the_null_ptr
in
    g0uint2uint_usint_uint(RegisterClassExW(it)) > 0u
end

fn class_given_back(module: ptr, class: Wide):<1> void = let
    val () = call_done(int_word(UnregisterClassW(wide_ptr(class), module)))
in
    wide_free(class)
end

(* v as an extent of the window, or the other when it is none. *)
fn extent_or{v:int}(v: int(v), other: PxPos):<> PxPos =
    if v <= 0 then
        other
    else if v <= PX_MAX_VALUE then
        v
    else
        other

(* The client area as it is; the one asked for when Windows does not say. *)
fn client_size(window: ptr):<!ref,!wrt> @(PxPos, PxPos) = let
    var area: Rect?
    val () = area.left := 0
    val () = area.top := 0
    val () = area.right := 0
    val () = area.bottom := 0
    val () = call_done(int_word(GetClientRect(window, area)))
    val w = area.right
    val h = area.bottom
in
    @(extent_or(w, PLAT_DEFAULT_W), extent_or(h, PLAT_DEFAULT_H))
end

(* The window, which is not shown yet, gets the size the program asks for, on the screen it is on. *)
fn sized(window: ptr):<1> void = let
    val @(w, h) = window_around(PLAT_DEFAULT_W, PLAT_DEFAULT_H, GetDpiForWindow(window))
    prval none = None_v{AtRest(null)}()
    val () = call_done(int_word(SetWindowPos(
        none | window,
        the_null_ptr,
        0,
        0,
        w,
        h,
        SWP_NOMOVE lor SWP_NOZORDER lor SWP_NOACTIVATE
    )))
    prval None_v() = none
in
end

fn selections_none():<> Selections =
    @{
        clipboard_due = false,
        clipboard_lost = false,
        putting = false,
        primary_owned = false,
        primary_due = false,
        clipboard_paste = false,
        primary_paste = false
    }

#define RING_ROOM 64

fn cell_made(surface: Surface):<1> [l:agz] (AtRest(l), mfree_gc_v(l) | ptr(l)) = let
    val (cell, gc | at) = ptr_alloc<WindowCell>()
    val () = at->ring := ring_make(RING_ROOM)
    val () = at->surface := surface
    val () = at->pointer := pointer_new()
    val () = at->selections := selections_none()
    val () = at->half := 0
    val () = at->units := bufn_make(TYPED_BYTES)
    val () = at->typed := buf_make(KEY_TEXT_BYTES)
    val () = at->ended := false
in
    (AT_REST(cell), gc | at)
end

fn cell_ended{l:agz}(rest: AtRest(l), gc: mfree_gc_v(l) | at: ptr(l)):<1> Surface = let
    prval AT_REST(cell) = rest
    val () = ring_free(at->ring)
    val () = bufn_free(at->units)
    val () = buf_free(at->typed)
    val surface = at->surface
    val () = ptr_free{WindowCell?}(gc, cell | at)
in
    surface
end

fn cell_tied{l:agz}(
    tied: !unit_v >> option_v(CellTied(l), r != 0) | window: ptr,
    at: ptr(l)
):<!ref,!wrt> #[r:int] int(r) = let
    var name = @[usint][CELL_NAME_UNITS] (g0int2uint_int_usint(0))
    val () = cell_named(name)
in
    SetPropW(tied | window, name, at)
end

fn cell_untied{l:agz}(tied: CellTied(l) | window: ptr):<!ref,!wrt> void = let
    var name = @[usint][CELL_NAME_UNITS] (g0int2uint_int_usint(0))
    val () = cell_named(name)
    (* the address of the cell, which is known *)
    val _ = RemovePropW(tied | window, name)
in
end

(* What is left when the window cannot be opened after all. *)
fn window_dropped(window: ptr, module: ptr, class: Wide):<1> void = let
    val () = call_done(int_word(DestroyWindow(window)))
in
    class_given_back(module, class)
end

(* From here on messages become events. The window is shown last. *)
fn window_ready(
    window: ptr,
    module: ptr,
    class: Wide,
    surface: Surface,
    w: PxPos,
    h: PxPos
):<1> PlatOpening = let
    val (rest, gc | at) = cell_made(surface)
    prval tied = unit_v()
    val is_tied = cell_tied(tied | window, at)
in
    if is_tied = 0 then let
        prval None_v() = tied
        val () = surface_close(window, cell_ended(rest, gc | at))
        val () = window_dropped(window, module, class)
    in
        refused("window_property", PlatNoDisplay())
    end else let
        prval Some_v(tied) = tied
        (* whether it was seen before *)
        val () = call_done(int_word(ShowWindow(rest | window, SW_SHOWDEFAULT)))
    in
        PlatReady(W32_WIN(
            rest, tied, gc | at,
            @{
                window = window,
                module = module,
                class = class,
                w = w,
                h = h,
                wake = the_null_ptr,
                running = On,
                text = bufn_make(KEY_TEXT_BYTES),
                text_n = 0,
                told = OfClipboard(),
                primary = None_vt()
            }
        ))
    end
end

fn window_made(module: ptr, class: Wide, title: !Wide):<1> PlatOpening = let
    val window = CreateWindowExW(
        0u,
        wide_ptr(class),
        wide_ptr(title),
        WS_OVERLAPPEDWINDOW,
        CW_USEDEFAULT,
        CW_USEDEFAULT,
        PLAT_DEFAULT_W,
        PLAT_DEFAULT_H,
        the_null_ptr,
        the_null_ptr,
        module,
        the_null_ptr
    )
in
    if ptr_is_null(window) then let
        val opening = refused("cannot_create_window", PlatNoDisplay())
        val () = class_given_back(module, class)
    in
        opening
    end else let
        val () = sized(window)
        val @(w, h) = client_size(window)
    in
        case+ surface_open(window, w, h) of
        | ~SurfaceReady(surface) => window_ready(window, module, class, surface, w, h)
        | ~SurfaceRefused() => let
                val () = window_dropped(window, module, class)
            in
                PlatRefused(PlatNoSurface())
            end
    end
end

fn class_open(module: ptr, name: Wide):<1> PlatOpening =
    if class_registered(module, name) then let
        val opening = (
            case+ wide_of_cstr("Anthracite") of
            | ~WideReady(title) => let
                    val opening = window_made(module, name, title)
                    val () = wide_free(title)
                in
                    opening
                end
            | ~WideRefused() => let
                    val () = class_given_back(module, name)
                in
                    refused("window_title", PlatNoDisplay())
                end
        ): PlatOpening
    in
        opening
    end else let
        val () = wide_free(name)
    in
        refused("cannot_register_class", PlatNoDisplay())
    end

implement plat_open() = let
    val () = pixels_as_they_are()
in
    case+ wide_of_cstr("AnthraciteWindow") of
    | ~WideReady(name) => class_open(GetModuleHandleW(the_null_ptr), name)
    | ~WideRefused() => refused("class_name", PlatNoDisplay())
end

(* ---- The end ---- *)

fn primary_dropped(primary: Option_vt(Buf)):<!ntm,!ref,!wrt> void =
    case+ primary of
    | ~None_vt() => ()
    | ~Some_vt(text) => buf_free(text)

implement plat_close(p) = let
    val+ ~W32_WIN(rest, tied, gc | at, r) = p
    val () = cell_untied(tied | r.window)
    val () = surface_close(r.window, cell_ended(rest, gc | at))
    val () = window_dropped(r.window, r.module, r.class)
    val () = primary_dropped(r.primary)
in
    bufn_free(r.text)
end

(* ---- The state ---- *)

implement w32_window(p) = let
    val+ W32_WIN(_, _, _ | _, r) = p
in
    r.window
end

implement w32_surface_exchange(p, next) = let
    val+ @W32_WIN(rest, _, _ | at, _) = p
    prval AT_REST(cell) = rest
    val was = at->surface
    val () = at->surface := next
    prval () = rest := AT_REST(cell)
    prval () = fold@(p)
in
    was
end

(* a pixel of the program is one of the screen *)
implement plat_fit(p) = let
    val @(w, h) = platform_dimensions(p)
in
    screen_as_is(w, h)
end

implement platform_dimensions(p) = let
    val+ W32_WIN(_, _, _ | _, r) = p
in
    @(r.w, r.h)
end

implement plat_set_wh(p, w, h) = let
    val+ @W32_WIN(_, _, _ | _, r) = p
    val () = r.w := w
    val () = r.h := h
in
    fold@(p)
end

fn has_ended(p: !Plat):<!ref> bool = let
    val+ @W32_WIN(rest, _, _ | at, _) = p
    prval AT_REST(cell) = rest
    val ended = at->ended
    prval () = rest := AT_REST(cell)
    prval () = fold@(p)
in
    ended
end

implement plat_running(p) =
    if stop_signal_came() then
        Off
    else if has_ended(p) then
        Off
    else let
        val+ W32_WIN(_, _, _ | _, r) = p
    in
        r.running
    end

implement plat_stop(p) = let
    val+ @W32_WIN(_, _, _ | _, r) = p
    val () = r.running := Off
in
    fold@(p)
end

implement plat_frame_bytes(p) = let
    val+ @W32_WIN(rest, _, _ | at, _) = p
    prval AT_REST(cell) = rest
    val bytes = surface_bytes(at->surface)
    prval () = rest := AT_REST(cell)
    prval () = fold@(p)
in
    bytes
end

implement plat_also_wake(p, wake) =
    if ptr_is_null(wake) then
        ()
    else let
        val+ @W32_WIN(_, _, _ | _, r) = p
        val () = r.wake := wake
    in
        fold@(p)
    end
