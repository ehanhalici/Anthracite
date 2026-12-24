(* OpenGL in a Wayland window: the device of the card the compositor draws with, an EGL context over its
   render node, and the frames, which go to the window's places as the card's own buffers
   (win_wl/wl_surface.sats) and come back from there. Nothing here is called to wait for the card or for the
   screen; one driver waits for its card by itself (gbm_surface_lock_front_buffer).

   What is missing is told by name and the window is refused (SurfaceRefused): nothing else draws instead. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
#include "mem_array.hats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"
staload "os/files.sats"
staload "os_posix/descriptor.sats"
staload "win/win.sats"
staload "win_wl/win_state.sats"
staload "win_wl/wl_surface.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_gpu/render_open.sats"
staload "gfx_gl/gl_device.sats"
staload "surf_gl_wl/card_node.sats"
staload "surf_gl_wl/card_places.sats"
staload "surf_gl_wl/egl.sats"
staload "surf_gl_wl/gbm.sats"
staload "surf_gl_wl/gl_screen.sats"
staload "surf_gl_wl/surf_state.sats"
#include "foundation/checked_ix.hats"

fn refused(reason: string):<1> SurfaceOpening = let
    val () = println!("event=platform_open status=rejected reason=", reason)
in
    SurfaceRefused()
end

(* ---- The card ---- *)

(* The render node of the card that device is a node of, from number k on; RENDER_END when it has none. *)
fun node_found{k:int | RENDER_FIRST <= k; k <= RENDER_END} .<RENDER_END-k>. (
    device: Wide,
    k: int(k)
):<1> [j:int | RENDER_FIRST <= j; j <= RENDER_END] int(j) =
    if k < RENDER_END then let
        val path = node_of_card(device, k)
        val there = path_exists(buf_cstr(path))
        val () = buf_free(path)
    in
        if there then k else node_found(device, k + 1)
    end else
        k

fn layouts_free(layouts: Layouts):<1> void = let
    val+ ~LAYOUTS(modifiers, gc | at, _) = layouts
in
    mem_array_ptr_free<Wide>(modifiers, gc | at, i2sz(CARD_MODIFIERS_MAX))
end

(* The c ways the compositor told, from the one numbered i on, into told. *)
fun layouts_copied{link:vtype}{c:nat | c <= CARD_MODIFIERS_MAX}{i:nat | i <= c} .<c-i>. (
    link: !link,
    ask: (!link, natLt(CARD_MODIFIERS_MAX)) -<fun> Wide,
    told: &(@[Wide][CARD_MODIFIERS_MAX]) >> _,
    c: int(c),
    i: int(i)
):<!wrt> void =
    if i < c then let
        val () = array_set_at_gint<Wide>(told, i, ask(link, i))
    in
        layouts_copied(link, ask, told, c, i + 1)
    end else
        ()

fn layouts_told{link:vtype}{c:nat | c <= CARD_MODIFIERS_MAX}(
    link: !link,
    ask: (!link, natLt(CARD_MODIFIERS_MAX)) -<fun> Wide,
    c: int(c)
):<1> Layouts = let
    val (modifiers, gc | at) = mem_array_ptr_alloc<Wide>(i2sz(CARD_MODIFIERS_MAX))
    val () = array_initize_elt<Wide>(!at, i2sz(CARD_MODIFIERS_MAX), MODIFIER_UNSAID)
    val () = layouts_copied(link, ask, !at, c, 0)
in
    LAYOUTS(modifiers, gc | at, c)
end

(* Of the c ways told, the ones from i on that the card has too, closed up behind the n of them before. *)
fun layouts_closed_up
    {l:agz}
    {d,m:int}
    {c:nat | c <= CARD_MODIFIERS_MAX}
    {i,n:nat | i <= c; n <= i}
    .<c-i>.
(
    held: !GbmDevice(l, d, m) | device: ptr(l),
    told: &(@[Wide][CARD_MODIFIERS_MAX]) >> _,
    c: int(c),
    i: int(i),
    n: int(n)
):<!wrt> natLte(CARD_MODIFIERS_MAX) =
    if i < c then let
        val modifier = array_get_at_gint<Wide>(told, i)
        val planes = int_word(gbm_device_get_format_modifier_plane_count(
            held | device,
            GBM_FORMAT_XRGB8888,
            modifier
        ))
    in
        if modifier_usable(modifier, planes) then let
            val () = array_set_at_gint<Wide>(told, n, modifier)
        in
            layouts_closed_up(held | device, told, c, i + 1, n + 1)
        end else
            layouts_closed_up(held | device, told, c, i + 1, n)
    end else
        n

(* Whether the driver's own choice is among the c ways told, from the one numbered i on. *)
fun has_unsaid{c:nat | c <= CARD_MODIFIERS_MAX}{i:nat | i <= c} .<c-i>. (
    told: &(@[Wide][CARD_MODIFIERS_MAX]),
    c: int(c),
    i: int(i)
):<> bool =
    if i < c then
        if array_get_at_gint<Wide>(told, i) = MODIFIER_UNSAID then
            true
        else
            has_unsaid(told, c, i + 1)
    else
        false

(* What the card and the compositor both have: false when that is nothing. *)
fn layouts_common{l:agz}{d,m:int}(
    held: !GbmDevice(l, d, m) | device: ptr(l),
    layouts: !Layouts
):<!wrt> bool = let
    val+ @LAYOUTS(modifiers, _ | at, count) = layouts
    val unsaid = has_unsaid(!at, count, 0)
    val () = count := layouts_closed_up(held | device, !at, count, 0, 0)
    val common = (if count > 0 then true else unsaid): bool
    prval () = fold@(layouts)
in
    common
end

(* ---- The configuration ---- *)

(* The first of the n configurations, from i on, whose surfaces have the format of the frames, or null. *)
fun config_found{p,l:agz}{m:int}{n:nat | n <= CONFIGS_MAX}{i:nat | i <= n} .<n-i>. (
    held: !EglDisplay(p, l, m) | display: ptr(p),
    configs: &(@[ptr][CONFIGS_MAX]),
    n: int(n),
    i: int(i)
):<1> ptr =
    if i < n then let
        val config = array_get_at_gint<ptr>(configs, i)
        var visual: int = 0
        val done = eglGetConfigAttrib(held | display, config, EGL_NATIVE_VISUAL_ID, visual)
    in
        if done = 0u then
            config_found(held | display, configs, n, i + 1)
        else if g0int2uint_int_uint(visual) = GBM_FORMAT_XRGB8888 then
            config
        else
            config_found(held | display, configs, n, i + 1)
    end else
        the_null_ptr

fn config_choose{p,l:agz}{m:int}(held: !EglDisplay(p, l, m) | display: ptr(p)):<1> ptr = let
    var attributes = @[int] (
        EGL_SURFACE_TYPE,
        EGL_WINDOW_BIT,
        EGL_RENDERABLE_TYPE,
        EGL_OPENGL_BIT,
        EGL_RED_SIZE,
        8,
        EGL_GREEN_SIZE,
        8,
        EGL_BLUE_SIZE,
        8,
        EGL_NONE
    )
    var configs = @[ptr][CONFIGS_MAX] (the_null_ptr)
    var count: int = 0
    val done = eglChooseConfig{..}{..}{5}(held | display, attributes, configs, CONFIGS_MAX, count)
    val n = int_word(count)
in
    if done = 0u then
        the_null_ptr
    else if n <= 0 then
        the_null_ptr
    else if n <= CONFIGS_MAX then
        config_found(held | display, configs, n, 0)
    else
        the_null_ptr
end

(* ---- Opening ---- *)

(* What is open so far is closed again, the last first. *)
fn device_left{l:agz}{d:nat}(
    device: GbmDevice(l, d, 0) | at: ptr(l),
    fd: int(d),
    layouts: Layouts,
    reason: string
):<1> SurfaceOpening = let
    val () = layouts_free(layouts)
    val (held | ()) = gbm_device_destroy(device | at)
    (* no action: the descriptor is gone whatever the answer *)
    val _ = os_close(held | fd)
in
    refused(reason)
end

fn display_left{l,p:agz}{d:nat}(
    device: GbmDevice(l, d, 1), display: EglDisplay(p, l, 0) | card: Card(l, p),
    fd: int(d),
    layouts: Layouts,
    reason: string
):<1> SurfaceOpening = let
    prval device = device
    (* no action: the display is of no more use whatever the answer *)
    val _ = eglTerminate(device, display | card.display)
in
    device_left(device | card.device, fd, layouts, reason)
end

fn context_left{l,p,c:agz}{d:nat}(
    device: GbmDevice(l, d, 1), display: EglDisplay(p, l, 1), context: EglContext(c, p, false) |
    card: Card(l, p),
    c: ptr(c),
    fd: int(d),
    layouts: Layouts,
    reason: string
):<1> SurfaceOpening = let
    prval display = display
    (* no action: a context that is there and not current goes *)
    val _ = eglDestroyContext(display, context | card.display, c)
in
    display_left(device, display | card, fd, layouts, reason)
end

(* The first surface has the size a window opens with: rend_open gives the frames the one it has. *)
fn context_open{l,p,c:agz}{d:nat}(
    device: GbmDevice(l, d, 1), display: EglDisplay(p, l, 1), context: EglContext(c, p, false) |
    card: Card(l, p),
    c: ptr(c),
    fd: int(d),
    layouts: Layouts
):<1> SurfaceOpening = let
    prval device = device
    prval display = display
    prval context = context
    val w = PLAT_DEFAULT_W
    val h = PLAT_DEFAULT_H
in
    case+ screen_make(device, display | card, layouts, w, h) of
    | ~ScreenNotMade() =>
        context_left(device, display, context | card, c, fd, layouts, "card_surface_failed")
    | ~ScreenMade(screen) => let
            val+ @SCREEN(_, drawing | _, e, _) = screen
            val begun = egl_begin(display, context, drawing | card.display, e, e, c)
        in
            if begun = 0u then let
                prval () = fold@(screen)
                val () = screen_free(device, display | card, screen)
            in
                context_left(
                    device, display, context | card,
                    c,
                    fd,
                    layouts,
                    "gl_make_current_failed"
                )
            end else let
                prval () = fold@(screen)
            in
                SurfaceReady(GL_SURFACE(
                    device, display, context | @{
                        fd = fd,
                        device = card.device,
                        display = card.display,
                        context = c,
                        config = card.config,
                        layouts = layouts,
                        screen = screen,
                        retired = RetiredNone(),
                        w = w,
                        h = h,
                        trouble = TroubleNone()
                    }
                ))
            end
        end
end

fn display_open{l,p:agz}{d:nat}(
    device: GbmDevice(l, d, 1), display: EglDisplay(p, l, 0) | at: ptr(l),
    p: ptr(p),
    fd: int(d),
    layouts: Layouts
):<1> SurfaceOpening = let
    prval device = device
    prval display = display
    val config = config_choose(display | p)
    val card = @{device = at, display = p, config = config}: Card(l, p)
in
    if ptr_is_null(config) then
        display_left(device, display | card, fd, layouts, "no_egl_config")
    else let
        var attributes = @[int] (
            EGL_CONTEXT_MAJOR_VERSION,
            3,
            EGL_CONTEXT_MINOR_VERSION,
            3,
            EGL_CONTEXT_OPENGL_PROFILE_MASK,
            EGL_CONTEXT_OPENGL_CORE_PROFILE_BIT,
            EGL_NONE
        )
        val (made | c) = eglCreateContext{..}{..}{3}(display | p, config, the_null_ptr, attributes)
    in
        if ptr_isnot_null(c) then let
            prval Some_v(context) = made
        in
            context_open(device, display, context | card, c, fd, layouts)
        end else let
            prval None_v() = made
        in
            display_left(device, display | card, fd, layouts, "gl_context_create_failed")
        end
    end
end

fn display_ready{l,p:agz}{d:nat}(
    device: GbmDevice(l, d, 1), display: EglDisplay(p, l, 0) | at: ptr(l),
    p: ptr(p),
    fd: int(d),
    layouts: Layouts
):<1> SurfaceOpening = let
    prval display = display
    val ready = eglInitialize(display | p, the_null_ptr, the_null_ptr)
    val card = @{device = at, display = p, config = the_null_ptr}: Card(l, p)
in
    if ready = 0u then
        display_left(device, display | card, fd, layouts, "egl_initialize_failed")
    else if eglBindAPI(EGL_OPENGL_API) = 0u then
        display_left(device, display | card, fd, layouts, "egl_without_opengl")
    else
        display_open(device, display | at, p, fd, layouts)
end

fn device_open{l:agz}{d:nat}(
    device: GbmDevice(l, d, 0) | at: ptr(l),
    fd: int(d),
    layouts: Layouts
):<1> SurfaceOpening = let
    prval device = device
    val (made | p) = eglGetPlatformDisplay(device | EGL_PLATFORM_GBM, at, the_null_ptr)
in
    if ptr_isnot_null(p) then let
        prval Some_v(display) = made
    in
        display_ready(device, display | at, p, fd, layouts)
    end else let
        prval None_v() = made
    in
        device_left(device | at, fd, layouts, "no_egl_display")
    end
end

(* The card's render node, and no other file of it. How the pixels may lie is settled before anything is made
   with it. *)
fn node_open(k: RenderNumber, layouts: Layouts):<1> SurfaceOpening = let
    val path = node_path(k)
    prval pf = unit_v()
    val fd = os_open(pf | buf_cstr(path), O_RDWR lor O_CLOEXEC)
    val () = buf_free(path)
in
    if fd >= 0 then let
        prval Some_v(held) = pf
        val (made | at) = gbm_create_device(held | fd)
    in
        if ptr_isnot_null(at) then let
            prval DeviceMade(device) = made
        in
            if layouts_common(device | at, layouts) then
                device_open(device | at, fd, layouts)
            else
                device_left(device | at, fd, layouts, "no_common_modifier")
        end else let
            prval DeviceNotMade(held) = made
            (* no action: the descriptor is gone whatever the answer *)
            val _ = os_close(held | fd)
            val () = layouts_free(layouts)
        in
            refused("no_gbm_device")
        end
    end else let
        prval None_v() = pf
        val () = layouts_free(layouts)
    in
        refused("render_node_not_opened")
    end
end

implement surface_open(link) =
    if ~card_learn(link, GBM_FORMAT_XRGB8888) then
        refused("no_card_buffers")
    else let
        val k = node_found(card_device(link), RENDER_FIRST)
    in
        if k < RENDER_END then let
            val c = card_modifiers(link)
            val layouts = layouts_told(link, lam (link, i) =<fun> card_modifier(link, i), c)
        in
            node_open(k, layouts)
        end else
            refused("no_render_node")
    end

implement surface_close(link, surface) = let
    val+ ~GL_SURFACE{l,p,c}{d}{k,n}(device, display, context | r) = surface
    val card = @{device = r.device, display = r.display, config = r.config}: Card(l, p)
    val screen = r.screen
    val+ @SCREEN(_, drawing | _, _, _) = screen
    (* no action: egl_end of egl.sats *)
    val _ = egl_end(display, context, drawing | r.display, the_null_ptr, the_null_ptr, the_null_ptr)
    prval () = fold@(screen)
    val () = retired_free{l,p}{d,2,2}(device, display | card, r.retired)
    val () = screen_free(device, display | card, screen)
    (* no action: a context that is there and not current goes *)
    val _ = eglDestroyContext(display, context | r.display, r.context)
    (* no action: the display is of no more use whatever the answer *)
    val _ = eglTerminate(device, display | r.display)
    val () = layouts_free(r.layouts)
    val (held | ()) = gbm_device_destroy(device | r.device)
    (* no action: the descriptor is gone whatever the answer *)
    val _ = os_close(held | r.fd)
in
end

(* ---- The size ---- *)

fn places_seen{link:vtype}(
    link: !link,
    ask: (!link, FramePlace) -<fun> PlaceState
):<> PlacesShown = let
    val first = is_shown_state(ask(link, 0))
    val second = is_shown_state(ask(link, 1))
    val third = is_shown_state(ask(link, 2))
    val fourth = is_shown_state(ask(link, 3))
in
    @{first = first, second = second, third = third, fourth = fourth}
end

(* Whether the log has it already. *)
fn is_told(known: Trouble, trouble: Trouble):<> bool =
    case+ known of
    | TroubleNone() => false
    | TroubleSize() => (
            case+ trouble of
            | TroubleNone() => false
            | TroubleSize() => true
            | TroubleFrame() => false
        )
    | TroubleFrame() => (
            case+ trouble of
            | TroubleNone() => false
            | TroubleSize() => false
            | TroubleFrame() => true
        )

(* The trouble is written when it begins, and not with every frame. *)
fn trouble_told(surface: !Surface, trouble: Trouble, reason: string):<1> void = let
    val+ @GL_SURFACE(_, _, _ | r) = surface
    val told = is_told(r.trouble, trouble)
    val () = r.trouble := trouble
    prval () = fold@(surface)
in
    if told then
        ()
    else
        println!("event=frame_buffer status=failed reason=", reason, " fallback=later_frame")
end

fn trouble_over(surface: !Surface):<!wrt> void = let
    val+ @GL_SURFACE(_, _, _ | r) = surface
    val () = r.trouble := TroubleNone()
in
    fold@(surface)
end

(* The buffers the compositor has read go back to where they are from. *)
fn buffers_returned(surface: !Surface, shown: PlacesShown):<!wrt> void = let
    val+ @GL_SURFACE{l,p,c}{d}{k,n}(device, display, _ | r) = surface
    val card = @{device = r.device, display = r.display, config = r.config}: Card(l, p)
    val () = screen_returned(r.screen, shown)
    val () = retired_returned{l,p}{d,2,2}(device, display | card, r.retired, shown)
in
    fold@(surface)
end

(* The surface that was drawn into until now: it stays for as long as the compositor has a frame of it. *)
fn screen_aside
    {l,p:agz}
    {d,b,o:int}
    {k,n:nat | k <= FRAMES_OUT_MAX; n <= FRAME_PLACES; k == 0 || n < FRAME_PLACES}
(
    device: !GbmDevice(l, d, b + n + 1) >> GbmDevice(l, d, b + m), display: !EglDisplay(
        p,
        l,
        o + n + 1
    ) >> EglDisplay(p, l, o + m) | card: Card(l, p),
    screen: Screen(l, p, k, false),
    k: int(k),
    retired: &Retired(l, p, n) >> Retired(l, p, m)
):<!wrt> #[m:nat | m <= FRAME_PLACES] void =
    if k = 0 then
        screen_free(device, display | card, screen)
    else
        retired := RetiredMore(screen, retired)

(* The frames go into a new surface of that size from now on. False when there can be no such surface: nothing
   changed then. *)
fn screen_changed(surface: !Surface, w: PxPos, h: PxPos):<!wrt> bool = let
    val+ @GL_SURFACE{l,p,c}{d}{k,n}(device, display, context | r) = surface
    val card = @{device = r.device, display = r.display, config = r.config}: Card(l, p)
    val k = screen_count(r.screen)
    val n = retired_count(r.retired)
    (* it always has: each of the ones aside has a frame at a place, and this one has another *)
    val has_room = (if k = 0 then true else n < FRAME_PLACES): [b:bool |
        ~b || k == 0 || n < FRAME_PLACES
    ] bool(b)
in
    if ~has_room then let
        prval () = fold@(surface)
    in
        false
    end else
        case+ screen_make(device, display | card, r.layouts, w, h) of
        | ~ScreenNotMade() => let
                prval () = fold@(surface)
            in
                false
            end
        | ~ScreenMade(screen) => let
                val+ @SCREEN(_, before | _, _, _) = r.screen
                val+ @SCREEN(_, drawing | _, e, _) = screen
                val turned =
                    egl_turn_to(display, context, before, drawing | r.display, e, e, r.context)
                prval () = fold@(screen)
                prval () = fold@(r.screen)
            in
                if turned = 0u then let
                    val () = screen_free(device, display | card, screen)
                    prval () = fold@(surface)
                in
                    false
                end else let
                    val () =
                        screen_aside{l,p}{d,2,2}(device, display | card, r.screen, k, r.retired)
                    val () = r.screen := screen
                    val () = r.w := w
                    val () = r.h := h
                    prval () = fold@(surface)
                in
                    true
                end
            end
end

fn has_size(surface: !Surface, w: PxPos, h: PxPos):<> bool = let
    val+ @GL_SURFACE(_, _, _ | r) = surface
    val same = r.w = w andalso r.h = h
    prval () = fold@(surface)
in
    same
end

(* What the compositor has read is given back first: the fewer surfaces there are. *)
implement surface_fit(link, surface, w, h) =
    if has_size(surface, w, h) then
        ()
    else let
        val shown = places_seen(link, lam (link, place) =<fun> place_state(link, place))
        val () = buffers_returned(surface, shown)
    in
        if screen_changed(surface, w, h) then
            ()
        else
            trouble_told(surface, TroubleSize(), "card_surface_failed")
    end

(* ---- The renderer ---- *)

(* The context of the window is current since plat_open; its frames get the size the window has now. *)
implement rend_open(p) = let
    val+ @WL_WIN(window) = p
    val w = window.w
    val h = window.h
    val () = surface_fit(window.link, window.surface, w, h)
    val fits = has_size(window.surface, w, h)
    prval () = fold@(p)
in
    if fits then
        case+ gl_device_open() of
        | ~GlReady(dev) => RendReady(render_over(dev))
        | ~GlRefused() => RendRefused(RendNoDevice())
    else
        RendRefused(RendNoDevice())
end

(* ---- A frame ---- *)

fn frame_taken(surface: !Surface, place: FramePlace):<!wrt> FrameTaking = let
    val+ @GL_SURFACE{l,p,c}{d}{k,n}(_, display, _ | r) = surface
    val card = @{device = r.device, display = r.display, config = r.config}: Card(l, p)
    val taking = frame_take(display | card, r.screen, r.layouts, place, r.w, r.h)
    prval () = fold@(surface)
in
    taking
end

fn asked_later(p: !Plat):<!wrt> void = let
    val+ @WL_WIN(window) = p
    val () = frame_later(window.link)
in
    fold@(p)
end

(* All of the window is told: a frame is drawn anew from edge to edge, and what differs from the one before is
   known to nobody. When the window does not show it, it asks for another one itself. *)
fn buffer_shown(p: !Plat, place: FramePlace, w: PxPos, h: PxPos):<!wrt> void = let
    val whole = @{x = 0, y = 0, w = w, h = h}: FramePart
    var parts = @[FramePart][FRAME_PARTS] (whole)
    val+ @WL_WIN(window) = p
    val fate = frame_show(window.link, place, parts, 1)
    prval () = fold@(p)
in
    case+ fate of
    | FrameShown() => ()
    | FrameOfThePast() => ()
    | FrameNotNow() => ()
end

(* The frame that was drawn goes to the place. *)
fn frame_out(p: !Plat, place: FramePlace, w: PxPos, h: PxPos):<1> void = let
    val+ @WL_WIN(window) = p
    val taking = frame_taken(window.surface, place)
    prval () = fold@(p)
in
    case+ taking of
    | ~FrameKept() => asked_later(p)
    | ~FrameStuck(reason) => let
            val+ @WL_WIN(window) = p
            val () = trouble_told(window.surface, TroubleFrame(), reason)
            prval () = fold@(p)
        in
            asked_later(p)
        end
    | ~FrameTaken(held | fd, buffer) => let
            val+ @WL_WIN(window) = p
            val () = trouble_over(window.surface)
            val there = place_card(held | window.link, place, fd, buffer)
            prval () = fold@(p)
        in
            if there then
                buffer_shown(p, place, w, h)
            else
                asked_later(p)
        end
end

(* The first place for a frame, after what came back was taken back; ~1 when the compositor reads them all. *)
fn place_ready(p: !Plat):<!wrt> [i:int | ~1 <= i; i < FRAME_PLACES] int(i) = let
    val+ @WL_WIN(window) = p
    val shown = places_seen(window.link, lam (link, place) =<fun> place_state(link, place))
    val () = buffers_returned(window.surface, shown)
    prval () = fold@(p)
in
    place_open(shown)
end

(* Whether the frames have the size of the window. When they do not, for want of a surface, it is tried again:
   for the frame after this one, which has been drawn. *)
fn is_fitting(p: !Plat):<1> bool = let
    val+ @WL_WIN(window) = p
    val fits = has_size(window.surface, window.w, window.h)
    val () = surface_fit(window.link, window.surface, window.w, window.h)
    prval () = fold@(p)
in
    fits
end

implement rend_present(r, p) =
    if is_fitting(p) then let
        val place = place_ready(p)
        val @(w, h) = platform_dimensions(p)
    in
        if place >= 0 then
            frame_out(p, place, w, h)
        else
            asked_later(p)
    end else
        asked_later(p)
