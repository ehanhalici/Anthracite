(* The window of a Wayland client: what the compositor has, the toplevel and its size, the scale and the
   screens (win_wl/wl_client.sats, win_wl/wl_steps.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "win/input.sats"
staload "win/win.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_requests.sats"
staload "win_wl/wl_scale.sats"
staload "win_wl/wl_steps.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/quotient.hats"

(* What the window is called, what compositors match it by, and its smallest size in screen pixels: as the
   X11 window has them. *)
#define WINDOW_TITLE "Anthracite"
#define WINDOW_APP_ID "Anthracite"
#define WINDOW_LEAST_W 640
#define WINDOW_LEAST_H 400

(* ---- What the compositor has ---- *)

typedef Offered = @{
    name = Word,
    version = natLte(I32_MAX)
}

(* Object have when it is there already, or when the compositor's is too old; else a new one bound to what is
   offered, with as much of it as the program knows. *)
fn bound{m:nat | m + 18 <= OUTPUT_WORDS}{k:int}{low,top:pos | top <= 16}(
    r: &Client >> _,
    m: int(m),
    have: ObjectOr0(k),
    offered: Offered,
    interface: ShortText,
    low: int(low),
    top: int(top)
):<!wrt> @(ObjectOr0(k), Written(m, 18)) = let
    val registry = r.ids.registry
    val there = offered.version
in
    if object_is(have) then
        @(have, m)
    else if there < low then
        @(have, m)
    else if object_is(registry) then let
        val made = object_new(r.table, have.face)
    in
        if object_is(made) then let
            val version = (if there < top then there else top): natLte(16)
            val m2 = wl_registry_bind(
                r.output,
                m,
                registry,
                offered.name,
                interface,
                word_of(version),
                made
            )
        in
            @(made, m2)
        end else
            @(have, m)
    end else
        @(have, m)
end

fn screen_at{i:nat | i < SCREENS}(screens: !Screens, i: int(i)):<> Screen = screens[i]

fn screen_put{i:nat | i < SCREENS}(screens: !Screens, i: int(i), screen: Screen):<!wrt> void =
    screens[i] := screen

(* The first row from i on whose screen has that number, SCREENS when there is none; 0 finds a free row. *)
fun screen_of{i:nat | i <= SCREENS} .<SCREENS-i>. (
    screens: !Screens,
    output: Word,
    i: int(i)
):<> [j:nat | j <= SCREENS] int(j) =
    if i >= SCREENS then
        SCREENS
    else let
        val screen = screen_at(screens, i)
    in
        if object_has(screen.output, output) then
            i
        else
            screen_of(screens, output, i + 1)
    end

fun screen_named{i:nat | i <= SCREENS} .<SCREENS-i>. (
    screens: !Screens,
    name: Word,
    i: int(i)
):<> [j:nat | j <= SCREENS] int(j) =
    if i >= SCREENS then
        SCREENS
    else let
        val screen = screen_at(screens, i)
    in
        if object_is(screen.output) then (
            if word_same(screen.name, name) then
                i
            else
                screen_named(screens, name, i + 1)
        ) else
            screen_named(screens, name, i + 1)
    end

(* The scale of the screens the window is on, the greatest of them; before it is on any, that of the first
   one. *)
fun screens_scale{i:nat | i <= SCREENS} .<SCREENS-i>. (
    screens: !Screens,
    i: int(i),
    first: ToldScale,
    entered: ToldScale
):<> ToldScale =
    if i >= SCREENS then
        (if entered > 0 then entered else first)
    else let
        val screen = screen_at(screens, i)
    in
        if ~object_is(screen.output) then
            screens_scale(screens, i + 1, first, entered)
        else if screen.entered andalso screen.scale > entered then
            screens_scale(screens, i + 1, first, screen.scale)
        else if first <= 0 then
            screens_scale(screens, i + 1, screen.scale, entered)
        else
            screens_scale(screens, i + 1, first, entered)
    end

(* One screen more, when there is a row for it. *)
fn screen_added{m:nat | m + 18 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    offered: Offered
):<!wrt> Written(m, 18) = let
    val i = screen_of(r.screens, word_of(0), 0)
in
    if i < SCREENS then let
        val @(output, m2) = bound(
            r,
            m,
            object_none(IF_wl_output()),
            offered,
            "wl_output",
            LOW_wl_output,
            TOP_wl_output
        )
        val () = screen_put(
            r.screens,
            i,
            @{name = offered.name, output = output, scale = 1, entered = false}
        )
    in
        m2
    end else
        m
end

fn screen_left{m:words_before}(
    r: &Client >> _,
    m: int(m),
    i: natLt(SCREENS)
):<!wrt> Written(m, 15) = let
    val screen = screen_at(r.screens, i)
    val output = screen.output
    val () = screen_put(
        r.screens,
        i,
        @{name = word_of(0), output = object_none(IF_wl_output()), scale = 1, entered = false}
    )
in
    if object_is(output) then let
        val () = object_gone(r.table, output)
        val m2 = wl_output_release(r.output, m, output)
    in
        window_follow(r, m2)
    end else
        m
end

(* The globals the program uses. *)
datatype Global =
    | GlobalCompositor
    | GlobalMemory
    | GlobalShell
    | GlobalSeat
    | GlobalScreen
    | GlobalData
    | GlobalPrimary
    | GlobalDecoration
    | GlobalViewporter
    | GlobalFractional
    | GlobalShape
    | GlobalCard
    | GlobalOther

fn global_of{b,n:nat | b + n <= INPUT_BYTES}(input: !InputBytes, b: int(b), n: int(n)):<> Global =
    if text_is(input, b, n, "wl_compositor") then
        GlobalCompositor()
    else if text_is(input, b, n, "wl_shm") then
        GlobalMemory()
    else if text_is(input, b, n, "xdg_wm_base") then
        GlobalShell()
    else if text_is(input, b, n, "wl_seat") then
        GlobalSeat()
    else if text_is(input, b, n, "wl_output") then
        GlobalScreen()
    else if text_is(input, b, n, "wl_data_device_manager") then
        GlobalData()
    else if text_is(input, b, n, "zwp_primary_selection_device_manager_v1") then
        GlobalPrimary()
    else if text_is(input, b, n, "zxdg_decoration_manager_v1") then
        GlobalDecoration()
    else if text_is(input, b, n, "wp_viewporter") then
        GlobalViewporter()
    else if text_is(input, b, n, "wp_fractional_scale_manager_v1") then
        GlobalFractional()
    else if text_is(input, b, n, "wp_cursor_shape_manager_v1") then
        GlobalShape()
    else if text_is(input, b, n, "zwp_linux_dmabuf_v1") then
        GlobalCard()
    else
        GlobalOther()

(* Seats of the program are one: the first the compositor names, or the next when that one is gone. *)
fn seat_offered{m:words_before}(
    r: &Client >> _,
    m: int(m),
    offered: Offered
):<!wrt> Written(m, 26) = let
    val before = r.ids.seat
    val @(seat, m2) = bound(r, m, r.ids.seat, offered, "wl_seat", LOW_wl_seat, TOP_wl_seat)
    val () = r.ids.seat := seat
in
    if before.id = seat.id then
        m2
    else let
        val () = r.seat_name := offered.name
    in
        seat_devices(r, m2)
    end
end

fn global_offered{m:words_before}(
    r: &Client >> _,
    m: int(m),
    global: Global,
    offered: Offered
):<!wrt> Written(m, 26) =
    case+ global of
    | GlobalCompositor() => let
            val @(object, m2) = bound(
                r,
                m,
                r.ids.compositor,
                offered,
                "wl_compositor",
                LOW_wl_compositor,
                TOP_wl_compositor
            )
            val () = r.ids.compositor := object
        in
            m2
        end
    | GlobalMemory() => let
            val @(object, m2) = bound(r, m, r.ids.shm, offered, "wl_shm", LOW_wl_shm, TOP_wl_shm)
            val () = r.ids.shm := object
        in
            m2
        end
    | GlobalShell() => let
            val @(object, m2) =
                bound(r, m, r.ids.wm_base, offered, "xdg_wm_base", LOW_xdg_wm_base, TOP_xdg_wm_base)
            val () = r.ids.wm_base := object
        in
            m2
        end
    | GlobalSeat() => seat_offered(r, m, offered)
    | GlobalScreen() => screen_added(r, m, offered)
    | GlobalData() => let
            val @(object, m2) = bound(
                r,
                m,
                r.ids.data_manager,
                offered,
                "wl_data_device_manager",
                LOW_wl_data_device_manager,
                TOP_wl_data_device_manager
            )
            val () = r.ids.data_manager := object
        in
            seat_devices(r, m2)
        end
    | GlobalPrimary() => let
            val @(object, m2) = bound(
                r,
                m,
                r.ids.primary_manager,
                offered,
                "zwp_primary_selection_device_manager_v1",
                LOW_zwp_primary_selection_device_manager_v1,
                TOP_zwp_primary_selection_device_manager_v1
            )
            val () = r.ids.primary_manager := object
        in
            seat_devices(r, m2)
        end
    | GlobalDecoration() => let
            val @(object, m2) = bound(
                r,
                m,
                r.ids.decoration_manager,
                offered,
                "zxdg_decoration_manager_v1",
                LOW_zxdg_decoration_manager_v1,
                TOP_zxdg_decoration_manager_v1
            )
            val () = r.ids.decoration_manager := object
        in
            m2
        end
    | GlobalViewporter() => let
            val @(object, m2) = bound(
                r,
                m,
                r.ids.viewporter,
                offered,
                "wp_viewporter",
                LOW_wp_viewporter,
                TOP_wp_viewporter
            )
            val () = r.ids.viewporter := object
        in
            m2
        end
    | GlobalFractional() => let
            val @(object, m2) = bound(
                r,
                m,
                r.ids.fractional_manager,
                offered,
                "wp_fractional_scale_manager_v1",
                LOW_wp_fractional_scale_manager_v1,
                TOP_wp_fractional_scale_manager_v1
            )
            val () = r.ids.fractional_manager := object
        in
            m2
        end
    | GlobalShape() => let
            val @(object, m2) = bound(
                r,
                m,
                r.ids.shape_manager,
                offered,
                "wp_cursor_shape_manager_v1",
                LOW_wp_cursor_shape_manager_v1,
                TOP_wp_cursor_shape_manager_v1
            )
            val () = r.ids.shape_manager := object
        in
            m2
        end
    (* asked for by a surface that draws with it alone (card_ask) *)
    | GlobalCard() => let
            val () = r.card.name := offered.name
            val () = r.card.version := offered.version
        in
            m
        end
    | GlobalOther() => m

implement step_registry(r, message, n, m) =
    if message.event = EV_wl_registry_global then (
        if message.words >= LEN_wl_registry_global then let
            val name = word_in(r, message, AT_wl_registry_global_name)
            val @(b, bytes) = bytes_in(r, message, AT_wl_registry_global_interface)
            val at = message.at + AT_wl_registry_global_interface
            val ending = message.at + message.words
        in
            if bytes < 0 then
                malformed(r, n, m)
            else if 4 * at + 4 + bytes > 4 * ending then
                malformed(r, n, m)
            else let
                val last = text_end(at, ending, bytes)
            in
                if last < ending then let
                    val version = word_count(word_at(r.input, last))
                    val global = global_of(r.input, b, bytes)
                    val offered = @{name = name, version = version}
                in
                    stepped_to(n, m, n, global_offered(r, m, global, offered))
                end else
                    malformed(r, n, m)
            end
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_registry_global_remove then (
        if message.words >= LEN_wl_registry_global_remove then let
            val name = word_in(r, message, AT_wl_registry_global_remove_name)
            val i = screen_named(r.screens, name, 0)
        in
            if i < SCREENS then
                stepped_to(n, m, n, screen_left(r, m, i))
            else if ~object_is(r.ids.seat) then
                stepped(n, m)
            else if word_same(r.seat_name, name) then
                seat_gone(r, n, m)
            else
                stepped(n, m)
        end else
            malformed(r, n, m)
    ) else
        stepped(n, m)

(* ---- The size ---- *)

(* The scale the frames are to have. Only a viewport can show one that is not whole. *)
fn scale_now(r: &Client):<> Scale = let
    val screens = screens_scale(r.screens, 0, 0, 0)
in
    if object_is(r.ids.viewport) then
        scale_of(r.fractional_scale, r.surface_scale, screens)
    else
        scale_of(0, r.surface_scale, screens)
end

fn least_size_told{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    scale: Scale
):<!wrt> Written(m, 4) = let
    val toplevel = r.ids.toplevel
in
    if object_is(toplevel) then
        xdg_toplevel_set_min_size(
            r.output,
            m,
            toplevel,
            word_of(unscaled_up(WINDOW_LEAST_W, scale)),
            word_of(unscaled_up(WINDOW_LEAST_H, scale))
        )
    else
        m
end

(* The frame that is shown has the pixels of the next one: it takes its shape, and no other is waited for. *)
fn shape_answered{m:nat | m + 9 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m)
):<!wrt> Written(m, 9) = let
    val surface = r.ids.surface
in
    if object_is(surface) then let
        val m2 = shape_taken(r, m, surface)
    in
        wl_surface_commit(r.output, m2, surface)
    end else
        m
end

fn same_shape(a: Geometry, b: Geometry):<> bool =
    a.w = b.w andalso a.h = b.h andalso a.scale = b.scale

fn same_size(a: Size, b: Size):<> bool = a.w = b.w andalso a.h = b.h

fn size_at_first(scale: Scale):<> @(Logical, Logical) =
    @(unscaled(PLAT_DEFAULT_W, scale), unscaled(PLAT_DEFAULT_H, scale))

(* The size the program chooses: the one the window has, once it has one. *)
fn size_of_now(r: &Client, scale: Scale):<> @(Logical, Logical) =
    if r.window.acked then
        @(r.window.next.w, r.window.next.h)
    else
        size_at_first(scale)

(* The same, but for a window that is enlarged no more: the one it had before. *)
fn size_chosen(r: &Client, scale: Scale):<> @(Logical, Logical) = let
    val w = r.window.kept_w
    val h = r.window.kept_h
in
    if r.window.enlarged then
        size_of_now(r, scale)
    else if w = 0 then
        size_of_now(r, scale)
    else if h = 0 then
        size_of_now(r, scale)
    else
        @(w, h)
end

fn size_kept(r: &Client >> _, w: LogicalOr0, h: LogicalOr0):<!wrt> void = let
    val () = r.window.kept_w := w
in
    r.window.kept_h := h
end

(* The length along one side: what is asked for, or what the program chooses. *)
fn length_next(asked: LogicalOr0, chosen: Logical):<> Logical = if asked > 0 then asked else chosen

implement window_follow{m}(r, m) = let
    val scale = scale_now(r)
    val before = r.window.next
    val @(chosen_w, chosen_h) = size_chosen(r, scale)
    val w = length_next(r.window.asked_w, chosen_w)
    val h = length_next(r.window.asked_h, chosen_h)
    val pixels = @{w = scaled(w, scale), h = scaled(h, scale)}: Size
    val next = @{w = w, h = h, scale = scale, pixels = pixels}
    val () = r.window.next := next
    (* it has gone back: from here on it has a size of its own *)
    val () =
        if r.window.enlarged then
            ()
        else
            size_kept(r, 0, 0)
    val () = r.resize_due := ~same_size(pixels, r.window.told)
    val m2 = (
        if scale = before.scale then
            m
        else
            least_size_told(r, m, scale)
    ): Written(m, 4)
in
    if ~r.window.acked then
        m2
    else if ~same_size(pixels, r.window.shown.pixels) then
        m2
    else if r.window.pending orelse ~same_shape(next, r.window.shown) then
        shape_answered(r, m2)
    else
        m2
end

(* ---- The toplevel ---- *)

(* A length of a configure: 0, and what is none, leaves it to the program; one beyond the range is held at its
   end. *)
fn length_asked(told: Word):<> LogicalOr0 = word_held(told, 0, LOGICAL_MAX)

(* Whether one of the k states from word i on enlarges the window. *)
fun is_enlarging{i,k:nat | 4 * i + 4 * k <= INPUT_BYTES} .<k>. (
    input: !InputBytes,
    i: int(i),
    k: int(k)
):<> bool =
    if k = 0 then
        false
    else let
        val state = word_at(input, i)
    in
        if word_is(state, EN_xdg_toplevel_state_maximized) then
            true
        else if word_is(state, EN_xdg_toplevel_state_fullscreen) then
            true
        else
            is_enlarging(input, i + 1, k - 1)
    end

(* The window is enlarged from now on: the size it has is the one it goes back to. One that never had a size of
   its own goes back to that of the start, which is known when it does. *)
fn enlarged_now(r: &Client >> _):<!wrt> void = let
    val () = r.window.enlarged := true
in
    if r.window.acked then
        size_kept(r, r.window.next.w, r.window.next.h)
    else
        size_kept(r, 0, 0)
end

fn enlarged_no_more(r: &Client >> _):<!wrt> void = let
    val () = r.window.enlarged := false
in
    if r.window.kept_w = 0 then let
        val @(w, h) = size_at_first(scale_now(r))
    in
        size_kept(r, w, h)
    end else
        ()
end

(* The states of a configure, whose bytes begin at word i. *)
fn states_told{i,n:nat | 4 * i + n <= INPUT_BYTES}(
    r: &Client >> _,
    i: int(i),
    bytes: int(n)
):<!wrt> void = let
    prval () = quotient_le{n,4}()
    prval () = quotient_mul_le{n}{4}()
    val before = r.window.enlarged
in
    if is_enlarging(r.input, i, arith_ndiv(bytes, 4)) then
        (if before then () else enlarged_now(r))
    else if before then
        enlarged_no_more(r)
    else
        ()
end

implement step_toplevel(r, message, n, m) =
    if message.event = EV_xdg_toplevel_configure then (
        if message.words >= LEN_xdg_toplevel_configure then let
            val i = message.at + AT_xdg_toplevel_configure_states
            val bytes = text_bytes(r.input, i, message.at + message.words)
            (* a list that says it reaches past its message tells nothing: the states stay as they were *)
            val () =
                if bytes >= 0 then
                    states_told(r, i + 1, bytes)
                else
                    ()
            val w = word_in(r, message, AT_xdg_toplevel_configure_width)
            val h = word_in(r, message, AT_xdg_toplevel_configure_height)
            val () = r.window.asked_w := length_asked(w)
            val () = r.window.asked_h := length_asked(h)
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_xdg_toplevel_close then
        stepped_to(n, m, event_put(r, n, event_bare(KindClose()), 0), m)
    else
        stepped(n, m)

implement step_xdg_surface(r, message, n, m) =
    if message.event <> EV_xdg_surface_configure then
        stepped(n, m)
    else if message.words >= LEN_xdg_surface_configure then let
        val () = r.window.serial := word_in(r, message, AT_xdg_surface_configure_serial)
        val () = r.window.pending := true
    in
        stepped_to(n, m, n, window_follow(r, m))
    end else
        malformed(r, n, m)

implement step_wm_base(r, message, n, m) = let
    val wm_base = r.ids.wm_base
in
    if message.event <> EV_xdg_wm_base_ping then
        stepped(n, m)
    else if message.words < LEN_xdg_wm_base_ping then
        malformed(r, n, m)
    else if object_is(wm_base) then let
        val serial = word_in(r, message, AT_xdg_wm_base_ping_serial)
    in
        stepped_to(n, m, n, xdg_wm_base_pong(r.output, m, wm_base, serial))
    end else
        stepped(n, m)
end

implement step_decoration(r, message, n, m) =
    if message.event <> EV_zxdg_toplevel_decoration_v1_configure then
        stepped(n, m)
    else if message.words < LEN_zxdg_toplevel_decoration_v1_configure then
        malformed(r, n, m)
    else if word_is(
        word_in(r, message, AT_zxdg_toplevel_decoration_v1_configure_mode),
        EN_zxdg_toplevel_decoration_v1_mode_server_side
    )
    then
        stepped(n, m)
    else
        stepped_for(n, m, StepUndecorated())

(* ---- The scale ---- *)

implement step_fractional(r, message, n, m) =
    if message.event <> EV_wp_fractional_scale_v1_preferred_scale then
        stepped(n, m)
    else if message.words >= LEN_wp_fractional_scale_v1_preferred_scale then let
        val scale = word_in(r, message, AT_wp_fractional_scale_v1_preferred_scale_scale)
        val () = r.fractional_scale := word_held(scale, 0, TOLD_SCALE_MAX)
    in
        stepped_to(n, m, n, window_follow(r, m))
    end else
        malformed(r, n, m)

implement step_output(r, message, n, m) =
    if message.event <> EV_wl_output_scale then
        stepped(n, m)
    else if message.words >= LEN_wl_output_scale then let
        val scale = word_in(r, message, AT_wl_output_scale_factor)
        val i = screen_of(r.screens, message.object, 0)
    in
        if i < SCREENS then let
            val screen = screen_at(r.screens, i)
            val () = screen_put(
                r.screens,
                i,
                @{
                    name = screen.name,
                    output = screen.output,
                    scale = word_held(scale, 0, TOLD_SCALE_MAX),
                    entered = screen.entered
                }
            )
        in
            stepped_to(n, m, n, window_follow(r, m))
        end else
            stepped(n, m)
    end else
        malformed(r, n, m)

(* The window comes onto a screen, or leaves it. *)
datatype Crossing =
    | CrossingIn
    | CrossingOut

fn is_in(crossing: Crossing):<> bool =
    case+ crossing of
    | CrossingIn() => true
    | CrossingOut() => false

fn screen_crossed{n:events_before}{m:words_before}(
    r: &Client >> _,
    output: Word,
    crossing: Crossing,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m) = let
    val i = (
        if word_is(output, 0) then
            SCREENS
        else
            screen_of(r.screens, output, 0)
    ): natLte(SCREENS)
in
    if i < SCREENS then let
        val screen = screen_at(r.screens, i)
        val () = screen_put(
            r.screens,
            i,
            @{
                name = screen.name,
                output = screen.output,
                scale = screen.scale,
                entered = is_in(crossing)
            }
        )
    in
        stepped_to(n, m, n, window_follow(r, m))
    end else
        stepped(n, m)
end

(* The cursor's surface tells of its screens too: nothing depends on them. *)
implement step_surface(r, message, n, m) =
    if ~object_has(r.ids.surface, message.object) then
        stepped(n, m)
    else if message.event = EV_wl_surface_enter then (
        if message.words >= LEN_wl_surface_enter then let
            val output = word_in(r, message, AT_wl_surface_enter_output)
        in
            screen_crossed(r, output, CrossingIn(), n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_surface_leave then (
        if message.words >= LEN_wl_surface_leave then let
            val output = word_in(r, message, AT_wl_surface_leave_output)
        in
            screen_crossed(r, output, CrossingOut(), n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_surface_preferred_buffer_scale then (
        if message.words >= LEN_wl_surface_preferred_buffer_scale then let
            val factor = word_in(r, message, AT_wl_surface_preferred_buffer_scale_factor)
            val () = r.surface_scale := word_held(factor, 0, TOLD_SCALE_MAX)
        in
            stepped_to(n, m, n, window_follow(r, m))
        end else
            malformed(r, n, m)
    ) else
        stepped(n, m)

(* ---- Opening ---- *)

(* The compositor answers when it has done everything before this. *)
fn sync_asked{m:nat | m + 3 <= OUTPUT_WORDS}(r: &Client >> _, m: int(m)):<!wrt> Written(m, 3) = let
    val sync = object_new(r.table, IF_wl_callback())
in
    if object_is(sync) then let
        val () = r.ids.sync := sync
    in
        wl_display_sync(r.output, m, @{face = IF_wl_display(), id = 1}, sync)
    end else
        m
end

implement client_begin(r) = let
    val m = r.written
    val registry = object_new(r.table, IF_wl_registry())
in
    if m + STEP_WORDS > OUTPUT_WORDS then
        ()
    else if object_is(registry) then let
        val () = r.ids.registry := registry
        val display = @{face = IF_wl_display(), id = 1}
        val m2 = wl_display_get_registry(r.output, m, display, registry)
    in
        r.written := sync_asked(r, m2)
    end else
        ()
end

implement client_synced(r) = ~object_is(r.ids.sync)

implement client_lacking(r) =
    if ~object_is(r.ids.compositor) then
        LackingCompositor()
    else if ~object_is(r.ids.shm) then
        LackingMemory()
    else if ~object_is(r.ids.wm_base) then
        LackingShell()
    else
        LackingNothing()

(* The title bar is the compositor's to draw. *)
fn decoration_asked{m:nat | m + 7 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    toplevel: Object(K_xdg_toplevel)
):<!wrt> Written(m, 7) = let
    val manager = r.ids.decoration_manager
in
    if object_is(manager) then let
        val decoration = object_new(r.table, IF_zxdg_toplevel_decoration_v1())
    in
        if object_is(decoration) then let
            val () = r.ids.decoration := decoration
            val m2 = zxdg_decoration_manager_v1_get_toplevel_decoration(
                r.output,
                m,
                manager,
                decoration,
                toplevel
            )
        in
            zxdg_toplevel_decoration_v1_set_mode(
                r.output,
                m2,
                decoration,
                word_of(EN_zxdg_toplevel_decoration_v1_mode_server_side)
            )
        end else
            m
    end else
        m
end

(* A scale that is not whole is shown through a viewport: without one it is of no use. *)
fn scale_asked{m:nat | m + 8 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    surface: Object(K_wl_surface)
):<!wrt> Written(m, 8) = let
    val viewporter = r.ids.viewporter
    val manager = r.ids.fractional_manager
in
    if ~object_is(viewporter) then
        m
    else if object_is(manager) then let
        val viewport = object_new(r.table, IF_wp_viewport())
        val fractional = object_new(r.table, IF_wp_fractional_scale_v1())
    in
        if ~object_is(viewport) then
            m
        else if object_is(fractional) then let
            val () = r.ids.viewport := viewport
            val () = r.ids.fractional := fractional
            val m2 = wp_viewporter_get_viewport(r.output, m, viewporter, viewport, surface)
        in
            wp_fractional_scale_manager_v1_get_fractional_scale(
                r.output,
                m2,
                manager,
                fractional,
                surface
            )
        end else
            m
    end else
        m
end

fn toplevel_begun{m:nat | m + 80 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    surface: Object(K_wl_surface),
    xdg_surface: Object(K_xdg_surface),
    toplevel: Object(K_xdg_toplevel)
):<!wrt> Written(m, 80) = let
    val () = r.ids.surface := surface
    val () = r.ids.xdg_surface := xdg_surface
    val () = r.ids.toplevel := toplevel
    val m = xdg_surface_get_toplevel(r.output, m, xdg_surface, toplevel)
    val m = xdg_toplevel_set_title(r.output, m, toplevel, WINDOW_TITLE)
    val m = xdg_toplevel_set_app_id(r.output, m, toplevel, WINDOW_APP_ID)
    val scale = scale_now(r)
    val m = least_size_told(r, m, scale)
    val m = decoration_asked(r, m, toplevel)
    val m = scale_asked(r, m, surface)
    val m = wl_surface_commit(r.output, m, surface)
in
    sync_asked(r, m)
end

implement window_begin(r) = let
    val m = r.written
    val compositor = r.ids.compositor
    val wm_base = r.ids.wm_base
    val surface = object_new(r.table, IF_wl_surface())
    val xdg_surface = object_new(r.table, IF_xdg_surface())
    val toplevel = object_new(r.table, IF_xdg_toplevel())
in
    if m + STEP_WORDS > OUTPUT_WORDS then
        ()
    else if ~object_is(compositor) then
        ()
    else if ~object_is(wm_base) then
        ()
    else if ~object_is(surface) then
        ()
    else if ~object_is(xdg_surface) then
        ()
    else if object_is(toplevel) then let
        val m2 = wl_compositor_create_surface(r.output, m, compositor, surface)
        val m3 = xdg_wm_base_get_xdg_surface(r.output, m2, wm_base, xdg_surface, surface)
    in
        r.written := toplevel_begun(r, m3, surface, xdg_surface, toplevel)
    end else
        ()
end

implement window_configured(r) = r.window.pending

implement window_size(r) = let
    val next = r.window.next
in
    @(scaled(next.w, next.scale), scaled(next.h, next.scale))
end

implement window_is_undecorated(r) = ~object_is(r.ids.decoration_manager)

implement window_has_primary(r) = object_is(r.ids.primary_manager)
