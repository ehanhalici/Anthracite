#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "win/event_words.sats"
staload "win/input.sats"
staload "win/key_symbol.sats"
staload "win/keymap.sats"
staload "win/typing.sats"
staload "win/win.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_requests.sats"
staload "win_wl/wl_scale.sats"
staload "win_wl/wl_steps.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/doc_pixel_ops.hats"
#include "mem_array.hats"
#include "foundation/quotient.hats"

(* ---- The state before the first message ---- *)

fn objects_none():<> ClientObjects =
    @{
        registry = object_none(IF_wl_registry()),
        sync = object_none(IF_wl_callback()),
        compositor = object_none(IF_wl_compositor()),
        shm = object_none(IF_wl_shm()),
        wm_base = object_none(IF_xdg_wm_base()),
        seat = object_none(IF_wl_seat()),
        pointer = object_none(IF_wl_pointer()),
        keyboard = object_none(IF_wl_keyboard()),
        data_manager = object_none(IF_wl_data_device_manager()),
        data_device = object_none(IF_wl_data_device()),
        primary_manager = object_none(IF_zwp_primary_selection_device_manager_v1()),
        primary_device = object_none(IF_zwp_primary_selection_device_v1()),
        decoration_manager = object_none(IF_zxdg_decoration_manager_v1()),
        viewporter = object_none(IF_wp_viewporter()),
        fractional_manager = object_none(IF_wp_fractional_scale_manager_v1()),
        shape_manager = object_none(IF_wp_cursor_shape_manager_v1()),
        shape_device = object_none(IF_wp_cursor_shape_device_v1()),
        surface = object_none(IF_wl_surface()),
        xdg_surface = object_none(IF_xdg_surface()),
        toplevel = object_none(IF_xdg_toplevel()),
        decoration = object_none(IF_zxdg_toplevel_decoration_v1()),
        viewport = object_none(IF_wp_viewport()),
        fractional = object_none(IF_wp_fractional_scale_v1()),
        cursor_surface = object_none(IF_wl_surface()),
        cursor_viewport = object_none(IF_wp_viewport()),
        cursor_buffer = object_none(IF_wl_buffer()),
        dmabuf = object_none(IF_zwp_linux_dmabuf_v1()),
        feedback = object_none(IF_zwp_linux_dmabuf_feedback_v1())
    }

fn screen_none():<> Screen =
    @{name = word_of(0), output = object_none(IF_wl_output()), scale = 1, entered = false}

fn size_none():<> Size = @{w = 0, h = 0}

fn geometry_at_first():<> Geometry =
    @{
        w = PLAT_DEFAULT_W,
        h = PLAT_DEFAULT_H,
        scale = SCALE_ONE,
        pixels = @{w = PLAT_DEFAULT_W, h = PLAT_DEFAULT_H}
    }

fn window_none():<> WindowShape =
    @{
        asked_w = 0,
        asked_h = 0,
        enlarged = false,
        kept_w = 0,
        kept_h = 0,
        pending = false,
        serial = word_of(0),
        next = geometry_at_first(),
        shown = geometry_at_first(),
        acked = false,
        told = size_none(),
        buffer_scale = 1
    }

fn pointer_none():<> PointerState =
    @{
        x = 0,
        y = 0,
        serial = word_of(0),
        inside = false,
        stepped = false,
        steps = 0,
        length = 0,
        wheel = 0,
        left = false,
        middle = false,
        right = false
    }

fn keyboard_none():<> KeyboardState =
    @{
        state = 0,
        layout = 0,
        typing = typing_none(),
        delay = 0,
        period = 0,
        repeating = false,
        key = 0,
        due = 0LL
    }

fn selection_none():<> SelectionState =
    @{
        own = false,
        forms_due = false,
        announcing = AnnounceNothing(),
        pastes = 0,
        own_paste_due = false
    }

fn selections_none():<> SelectionObjects =
    @{
        clipboard_offer = object_none(IF_wl_data_offer()),
        primary_offer = object_none(IF_zwp_primary_selection_offer_v1()),
        dragged = object_none(IF_wl_data_offer()),
        clipboard_source = object_none(IF_wl_data_source()),
        primary_source = object_none(IF_zwp_primary_selection_source_v1())
    }

fn frame_none():<> FrameRow =
    @{buffer = object_none(IF_wl_buffer()), size = size_none(), shown = false}

fn modifier_none():<> Modifier = @{high = word_of(0), low = word_of(0)}

fn card_none():<> CardState =
    @{
        name = word_of(0),
        version = 0,
        format = word_of(0),
        device = modifier_none(),
        for_device = false,
        modifiers = 0,
        told = false
    }

fn retry_none():<> FrameRetry = @{pause = 0, due = 0LL}

implement event_bare(kind) =
    @{
        kind = kind,
        x = 0,
        y = 0,
        button = ReadNoButton(),
        mods = @{ctrl = false, shift = false, alt = false},
        key = 0,
        letter = 0
    }

fn event_of(raw: ToldEvent, typed: natLt(KEY_TEXT_BYTES)):<> ClientEvent =
    @{raw = raw, typed = typed, ask = AskNothing(), which = OfClipboard()}

fn event_none():<> ClientEvent = event_of(event_bare(KindNone()), 0)

implement client_make() =
    @{
        input = bufn_make(INPUT_BYTES),
        waiting = @(0, 0),
        output = bufn_make(OUTPUT_BYTES),
        written = 0,
        sent = 0,
        table = objects_make(),
        ids = objects_none(),
        seat_name = word_of(0),
        screens = mem_array_make_elt<Screen>(i2sz(SCREENS), screen_none()),
        fractional_scale = 0,
        surface_scale = 0,
        window = window_none(),
        pointer = pointer_none(),
        keyboard = keyboard_none(),
        map = keymap_us(),
        serial = word_of(0),
        has_serial = false,
        clipboard = selection_none(),
        primary = selection_none(),
        selections = selections_none(),
        frames = mem_array_make_elt<FrameRow>(i2sz(FRAME_ROWS), frame_none()),
        frame_wait = WaitsNot(),
        retry = retry_none(),
        expose_due = false,
        cursor_due = false,
        cursor_scale = 0,
        card = card_none(),
        modifiers = mem_array_make_elt<Modifier>(i2sz(MODIFIERS), modifier_none()),
        formats = FormatsNone(),
        events = mem_array_make_elt<ClientEvent>(i2sz(EVENTS), event_none()),
        queue = @(0, 0),
        texts = bufn_make(TEXTS_BYTES),
        stroke = bufn_make(KEY_TEXT_BYTES),
        resize_due = false,
        paste_came = false,
        lost = LostNot(),
        close_due = false,
        error = @{object = word_of(0), code = word_of(0), at = 0, bytes = 0},
        file_bytes = 0,
        asked_form = FormOther(),
        asked_which = OfClipboard()
    }

fn formats_free(formats: FormatTable):<1> void =
    case+ formats of
    | ~FormatsNone() => ()
    | ~FormatsAt(bytes, _) => bufn_free(bytes)

implement client_free(r) = let
    val () = bufn_free(r.input)
    val () = bufn_free(r.output)
    val () = bufn_free(r.stroke)
    val () = objects_free(r.table)
    val () = mem_array_free<Screen>(r.screens, i2sz(SCREENS))
    val () = keymap_free(r.map)
    val () = mem_array_free<FrameRow>(r.frames, i2sz(FRAME_ROWS))
    val () = mem_array_free<Modifier>(r.modifiers, i2sz(MODIFIERS))
    val () = formats_free(r.formats)
    val () = mem_array_free<ClientEvent>(r.events, i2sz(EVENTS))
in
    bufn_free(r.texts)
end

implement lost_reason_name(why) =
    case+ why of
    | LostNot() => "none"
    | LostClosed() => "closed"
    | LostSocket() => "socket_failed"
    | LostUnreadable() => "unreadable_message"
    | LostProtocol() => "protocol_error"
    | LostDescriptors() => "missing_descriptor"
    | LostImport() => "buffer_not_imported"

(* ---- What the steps share ---- *)

implement stepped(n, m) = @{events = n, written = m, step = StepDone()}

implement stepped_to(n, m, events, written) =
    @{events = events, written = written, step = StepDone()}

implement stepped_for(n, m, step) = @{events = n, written = m, step = step}

implement malformed(r, n, m) = let
    val () = client_lose(r, LostUnreadable())
in
    stepped_for(n, m, StepLost())
end

implement word_in(r, message, k) = word_at(r.input, message.at + k)

implement bytes_in(r, message, k) = let
    val i = message.at + k
    val n = text_bytes(r.input, i, message.at + message.words)
in
    @(4 * i + 4, n)
end

fn event_store{n:nat | n < EVENTS}(events: !Events, n: int(n), event: ClientEvent):<!wrt> void =
    events[n] := event

fn event_at{n:nat | n < EVENTS}(events: !Events, n: int(n)):<> ClientEvent = events[n]

implement event_put(r, n, raw, typed) = let
    val () = event_store(r.events, n, event_of(raw, typed))
in
    n + 1
end

implement event_bytes_asked(r, n, which) = let
    val event = @{raw = event_bare(KindSelReq()), typed = 0, ask = AskBytes(), which = which}
    val () = event_store(r.events, n, event)
in
    n + 1
end

(* ---- One message ---- *)

(* The display speaks of numbers that are free again, and of what the program did wrong. *)
fn step_display{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m) =
    if message.event = EV_wl_display_delete_id then (
        if message.words >= LEN_wl_display_delete_id then let
            val id = word_in(r, message, AT_wl_display_delete_id_id)
            val () = object_forgotten(r.table, id)
            val () = frame_returned(r)
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_display_error then (
        if message.words >= LEN_wl_display_error then let
            val object = word_in(r, message, AT_wl_display_error_object_id)
            val code = word_in(r, message, AT_wl_display_error_code)
            val @(at, bytes) = bytes_in(r, message, AT_wl_display_error_message)
            val told = (if bytes >= 0 then bytes else 0): natLte(INPUT_BYTES)
            val () = r.error := @{object = object, code = code, at = at, bytes = told}
            val () = client_lose(r, LostProtocol())
        in
            stepped_for(n, m, StepLost())
        end else
            malformed(r, n, m)
    ) else
        stepped(n, m)

(* The answer to a sync: the compositor ends the callback itself. *)
fn step_callback{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m) = let
    val sync = r.ids.sync
in
    if message.event <> EV_wl_callback_done then
        stepped(n, m)
    else if ~object_has(sync, message.object) then
        stepped(n, m)
    else let
        val () = object_gone(r.table, sync)
        val () = r.ids.sync := object_none(IF_wl_callback())
    in
        stepped(n, m)
    end
end

(* A message of an object that is there, by its interface. *)
fn step_live{n:events_before}{m:words_before}(
    r: &Client >> _,
    face: AnyInterface,
    message: Message,
    n: int(n),
    m: int(m),
    now: Instant
):<!wrt> Progress(n, m) =
    case+ face of
    | IF_wl_display() => step_display(r, message, n, m)
    | IF_wl_registry() => step_registry(r, message, n, m)
    | IF_wl_callback() => step_callback(r, message, n, m)
    | IF_wl_buffer() => step_buffer(r, message, n, m)
    | IF_wl_surface() => step_surface(r, message, n, m)
    | IF_wl_seat() => step_seat(r, message, n, m)
    | IF_wl_pointer() => step_pointer(r, message, n, m)
    | IF_wl_keyboard() => step_keyboard(r, message, n, m, now)
    | IF_wl_output() => step_output(r, message, n, m)
    | IF_wl_data_device() => step_data_device(r, message, n, m)
    | IF_wl_data_offer() => step_data_offer(r, message, n, m)
    | IF_wl_data_source() => step_data_source(r, message, n, m)
    | IF_xdg_wm_base() => step_wm_base(r, message, n, m)
    | IF_xdg_surface() => step_xdg_surface(r, message, n, m)
    | IF_xdg_toplevel() => step_toplevel(r, message, n, m)
    | IF_zxdg_toplevel_decoration_v1() => step_decoration(r, message, n, m)
    | IF_wp_fractional_scale_v1() => step_fractional(r, message, n, m)
    | IF_zwp_primary_selection_device_v1() => step_primary_device(r, message, n, m)
    | IF_zwp_primary_selection_offer_v1() => step_primary_offer(r, message, n, m)
    | IF_zwp_primary_selection_source_v1() => step_primary_source(r, message, n, m)
    | IF_zwp_linux_buffer_params_v1() => step_buffer_params(r, message, n, m)
    | IF_zwp_linux_dmabuf_feedback_v1() => step_feedback(r, message, n, m)
    (* nothing they tell is of use here *)
    | IF_wl_compositor() => stepped(n, m)
    | IF_wl_shm() => stepped(n, m)
    | IF_wl_shm_pool() => stepped(n, m)
    | IF_wl_data_device_manager() => stepped(n, m)
    | IF_zxdg_decoration_manager_v1() => stepped(n, m)
    | IF_wp_viewporter() => stepped(n, m)
    | IF_wp_viewport() => stepped(n, m)
    | IF_wp_fractional_scale_manager_v1() => stepped(n, m)
    | IF_zwp_primary_selection_device_manager_v1() => stepped(n, m)
    | IF_wp_cursor_shape_manager_v1() => stepped(n, m)
    | IF_wp_cursor_shape_device_v1() => stepped(n, m)
    | IF_zwp_linux_dmabuf_v1() => stepped(n, m)

(* What a message of an object that is gone still means: it was on its way when the program let go of it. *)
datatype GoneMeaning =
    | GoneNothing
    (* a descriptor came with it *)
    | GoneDescriptor
    (* a buffer of the graphics card cannot be read *)
    | GoneImport

fn gone_meaning(face: AnyInterface, event: natLt(65536)):<> GoneMeaning =
    case+ face of
    | IF_wl_keyboard() =>
        if event = EV_wl_keyboard_keymap then
            GoneDescriptor()
        else
            GoneNothing()
    | IF_wl_data_source() =>
        if event = EV_wl_data_source_send then
            GoneDescriptor()
        else
            GoneNothing()
    | IF_zwp_primary_selection_source_v1() =>
        if event = EV_zwp_primary_selection_source_v1_send then
            GoneDescriptor()
        else
            GoneNothing()
    | IF_zwp_linux_dmabuf_feedback_v1() =>
        if event = EV_zwp_linux_dmabuf_feedback_v1_format_table then
            GoneDescriptor()
        else
            GoneNothing()
    | IF_zwp_linux_buffer_params_v1() =>
        if event = EV_zwp_linux_buffer_params_v1_failed then
            GoneImport()
        else
            GoneNothing()
    | IF_wl_display() => GoneNothing()
    | IF_wl_registry() => GoneNothing()
    | IF_wl_callback() => GoneNothing()
    | IF_wl_compositor() => GoneNothing()
    | IF_wl_shm() => GoneNothing()
    | IF_wl_shm_pool() => GoneNothing()
    | IF_wl_buffer() => GoneNothing()
    | IF_wl_surface() => GoneNothing()
    | IF_wl_seat() => GoneNothing()
    | IF_wl_pointer() => GoneNothing()
    | IF_wl_output() => GoneNothing()
    | IF_wl_data_device_manager() => GoneNothing()
    | IF_wl_data_device() => GoneNothing()
    | IF_wl_data_offer() => GoneNothing()
    | IF_xdg_wm_base() => GoneNothing()
    | IF_xdg_surface() => GoneNothing()
    | IF_xdg_toplevel() => GoneNothing()
    | IF_zxdg_decoration_manager_v1() => GoneNothing()
    | IF_zxdg_toplevel_decoration_v1() => GoneNothing()
    | IF_wp_viewporter() => GoneNothing()
    | IF_wp_viewport() => GoneNothing()
    | IF_wp_fractional_scale_manager_v1() => GoneNothing()
    | IF_wp_fractional_scale_v1() => GoneNothing()
    | IF_zwp_primary_selection_device_manager_v1() => GoneNothing()
    | IF_zwp_primary_selection_device_v1() => GoneNothing()
    | IF_zwp_primary_selection_offer_v1() => GoneNothing()
    | IF_wp_cursor_shape_manager_v1() => GoneNothing()
    | IF_wp_cursor_shape_device_v1() => GoneNothing()
    | IF_zwp_linux_dmabuf_v1() => GoneNothing()

fn step_gone{n:events_before}{m:words_before}(
    r: &Client >> _,
    face: AnyInterface,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m) =
    case+ gone_meaning(face, message.event) of
    | GoneNothing() => stepped(n, m)
    | GoneDescriptor() => stepped_for(n, m, StepUnused())
    | GoneImport() => let
            val () = client_lose(r, LostImport())
        in
            stepped_for(n, m, StepLost())
        end

(* The message goes to its object; one the table has no place for is passed over. *)
fn step_object{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m),
    now: Instant
):<!wrt> Progress(n, m) = let
    val place = object_place(message.object)
in
    if place >= 0 then let
        val row = object_row(r.table, place)
    in
        case+ row.life of
        | LifeHere() => step_live(r, row.face, message, n, m, now)
        | LifeGone() => step_gone(r, row.face, message, n, m)
        | LifeNone() => stepped(n, m)
    end else
        stepped(n, m)
end

fn message_taken{h,n:nat | h <= n; n + EVENT_ROOM <= EVENTS}{m:words_before}(
    r: &Client >> _,
    h: int(h),
    n: int(n),
    m: int(m),
    now: Instant
):<!wrt> Step = let
    val @(s, e) = r.waiting
    val words = message_head(r.input, s, e)
in
    if words = HEAD_PARTIAL then
        StepIdle()
    else if words = HEAD_BROKEN then let
        val () = client_lose(r, LostUnreadable())
    in
        StepLost()
    end else let
        val message = @{
            at = s,
            words = words,
            object = word_at(r.input, s),
            event = word_low(word_at(r.input, s + 1))
        }
        val progress = step_object(r, message, n, m, now)
    in
        if client_is_lost(r) then
            StepLost()
        else let
            val () = r.waiting := @(s + words, e)
            val () = r.queue := @(h, progress.events)
            val () = r.written := progress.written
        in
            progress.step
        end
    end
end

(* The wheel turned: one event for each whole turn, before the next message. *)
fn wheel_turned{h,n:nat | h <= n; n < EVENTS}(
    r: &Client >> _,
    h: int(h),
    n: int(n),
    button: ButtonRead,
    left: WheelParts
):<!wrt> Step = let
    val () = r.pointer.wheel := left
    val raw = @{
        kind = KindWheel(),
        x = r.pointer.x,
        y = r.pointer.y,
        button = button,
        mods = modifiers_told(r.keyboard.state),
        key = 0,
        letter = 0
    }
    val after = event_put(r, n, raw, 0)
    val () = r.queue := @(h, after)
in
    StepDone()
end

implement client_step(r, now) = let
    val @(h, n) = r.queue
    val m = r.written
    val wheel = r.pointer.wheel
in
    if client_is_lost(r) then
        StepIdle()
    else if n + EVENT_ROOM > EVENTS then
        StepBlocked()
    else if wheel >= WHEEL_PARTS then
        wheel_turned(r, h, n, ReadWheelDown(), wheel - WHEEL_PARTS)
    else if wheel <= ~WHEEL_PARTS then
        wheel_turned(r, h, n, ReadWheelUp(), wheel + WHEEL_PARTS)
    else if m + STEP_WORDS > OUTPUT_WORDS then
        StepBlocked()
    else
        message_taken(r, h, n, m, now)
end

(* ---- The buffers ---- *)

implement input_end(r) = let
    val @(s, e) = r.waiting
    val () = bufn_move(r.input, 0, 4 * s, e - 4 * s)
    val () = r.waiting := @(0, e - 4 * s)
in
    e - 4 * s
end

implement input_came(r, k) = let
    val @(s, e) = r.waiting
in
    if k <= INPUT_BYTES - e then
        r.waiting := @(s, e + k)
    else
        ()
end

implement output_waiting(r) = let
    val from = r.sent
    val to = 4 * r.written
in
    if from <= to then @(from, to) else @(to, to)
end

(* The words that went out whole make room; what is left of one stays where it began. *)
implement output_sent(r, k) = let
    val m = r.written
    val from = r.sent
in
    if from > 4 * m then
        ()
    else if k > 4 * m - from then
        ()
    else let
        val gone = from + k
        val words = quotient(gone, 4)
    in
        if words <= m then let
            val () = bufn_move(r.output, 0, 4 * words, 4 * (m - words))
            val () = r.written := m - words
        in
            if gone >= 4 * words then
                r.sent := gone - 4 * words
            else
                ()
        end else
            ()
    end
end

implement output_is_full(r) = r.written + STEP_WORDS > OUTPUT_WORDS

implement client_lose(r, why) =
    case+ r.lost of
    | LostNot() => let
            val () = r.lost := why
            val () = r.close_due := true
            val () = r.written := 0
            val () = r.sent := 0
            val () = r.waiting := @(0, 0)
        in
            r.keyboard.repeating := false
        end
    | LostClosed() => ()
    | LostSocket() => ()
    | LostUnreadable() => ()
    | LostProtocol() => ()
    | LostDescriptors() => ()
    | LostImport() => ()

implement client_is_lost(r) =
    case+ r.lost of
    | LostNot() => false
    | LostClosed() => true
    | LostSocket() => true
    | LostUnreadable() => true
    | LostProtocol() => true
    | LostDescriptors() => true
    | LostImport() => true

(* ---- What the program is told ---- *)

(* What is told ahead of the queue: each is one thing however often it came about. *)
datatype Due =
    | DueNothing
    | DueResize
    | DueExpose
    | DueForm
    | DuePrimaryForm
    | DueOwnPaste
    | DuePrimaryOwnPaste
    | DuePaste

fn due_of(r: &Client):<> Due =
    if r.resize_due then
        DueResize()
    else if r.expose_due then
        DueExpose()
    else if r.clipboard.forms_due then
        DueForm()
    else if r.primary.forms_due then
        DuePrimaryForm()
    else if r.clipboard.own_paste_due then
        DueOwnPaste()
    else if r.primary.own_paste_due then
        DuePrimaryOwnPaste()
    else if r.paste_came then
        DuePaste()
    else
        DueNothing()

fn due_count(due: Due):<> natLte(1) =
    case+ due of
    | DueNothing() => 0
    | DueResize() => 1
    | DueExpose() => 1
    | DueForm() => 1
    | DuePrimaryForm() => 1
    | DueOwnPaste() => 1
    | DuePrimaryOwnPaste() => 1
    | DuePaste() => 1

(* The window closes when everything before it was taken. *)
fn close_count(r: &Client):<> natLte(1) = if r.close_due then 1 else 0

implement events_waiting(r) = let
    val @(h, n) = r.queue
in
    n - h + due_count(due_of(r)) + close_count(r)
end

fn resize_taken(r: &Client >> _):<!wrt> ClientEvent = let
    val size = r.window.next.pixels
    val () = r.window.told := size
    val () = r.resize_due := false
    val raw = @{
        kind = KindResize(),
        x = size.w,
        y = size.h,
        button = ReadNoButton(),
        mods = @{ctrl = false, shift = false, alt = false},
        key = 0,
        letter = 0
    }
in
    event_of(raw, 0)
end

fn asked_for(ask: SelectionAsk, which: SelectionName):<> ClientEvent =
    @{raw = event_bare(KindSelReq()), typed = 0, ask = ask, which = which}

fn queue_taken(r: &Client >> _, text: !BufN(KEY_TEXT_BYTES)):<!wrt> ClientEvent = let
    val @(h, n) = r.queue
in
    if h < n then let
        val event = event_at(r.events, h)
        val () = bufn_copy(text, 0, r.texts, KEY_TEXT_BYTES * h, event.typed)
        val () =
            if h + 1 < n then
                r.queue := @(h + 1, n)
            else
                r.queue := @(0, 0)
    in
        event
    end else if r.close_due then let
        val () = r.close_due := false
    in
        event_of(event_bare(KindClose()), 0)
    end else
        event_none()
end

implement event_take(r, text) =
    case+ due_of(r) of
    | DueResize() => resize_taken(r)
    | DueExpose() => let
            val () = r.expose_due := false
        in
            event_of(event_bare(KindExpose()), 0)
        end
    | DueForm() => let
            val () = r.clipboard.forms_due := false
        in
            asked_for(AskForm(), OfClipboard())
        end
    | DuePrimaryForm() => let
            val () = r.primary.forms_due := false
        in
            asked_for(AskForm(), OfPrimary())
        end
    | DueOwnPaste() => let
            val () = r.clipboard.own_paste_due := false
        in
            asked_for(AskOwnPaste(), OfClipboard())
        end
    | DuePrimaryOwnPaste() => let
            val () = r.primary.own_paste_due := false
        in
            asked_for(AskOwnPaste(), OfPrimary())
        end
    | DuePaste() => let
            val () = r.paste_came := false
        in
            event_of(event_bare(KindSelNotify()), 0)
        end
    | DueNothing() => queue_taken(r, text)

implement client_paste_came(r) = r.paste_came := true

(* ---- A held key ---- *)

implement repeat_due(r) =
    if r.keyboard.repeating then
        r.keyboard.due
    else
        0LL

(* The nanoseconds of so many milliseconds. *)
fn span_of{k:nat | k <= REPEAT_MS_MAX}(ms: int(k)):<> [d:nat | d <= 10000000000] llint(d) =
    llint_mul(g1int2int_int_llint(ms), 1000000LL)

(* The later of when the next stroke would be due and now: strokes that were missed are not made up for. *)
fn stroke_after(due: Deadline, now: Instant, period: RepeatMs):<> Deadline =
    if due + span_of(period) > now then (
        if due + span_of(period) <= now + span_of(period) then
            due + span_of(period)
        else
            now
    ) else
        now

implement client_repeat(r, now) = let
    val @(h, n) = r.queue
in
    if ~r.keyboard.repeating then
        ()
    else if now < r.keyboard.due then
        ()
    else if n < EVENTS then let
        val () = r.keyboard.due := stroke_after(r.keyboard.due, now, r.keyboard.period)
        val after = key_stroke(r, n, r.keyboard.key)
    in
        r.queue := @(h, after)
    end else
        ()
end

implement client_keymap(r, map) = let
    val old = r.map
    val () = r.map := map
    val () = r.keyboard.repeating := false
    val () = r.keyboard.typing := typing_none()
in
    keymap_free(old)
end

(* ---- A frame there was no memory for ---- *)

implement retry_due(r) =
    if client_is_lost(r) then
        0LL
    else
        case+ r.frame_wait of
        | WaitsForMemory() => r.retry.due
        | WaitsForRoom() => 0LL
        | WaitsForReturn() => 0LL
        | WaitsNot() => 0LL

fn pause_after(pause: natLte(RETRY_MS_MAX)):<> [p:pos | p <= RETRY_MS_MAX] int(p) =
    if pause = 0 then
        RETRY_MS_FIRST
    else if 2 * pause <= RETRY_MS_MAX then
        2 * pause
    else
        RETRY_MS_MAX

fn pause_begun(r: &Client >> _, now: Instant):<!wrt> RetryNews = let
    val before = r.retry.pause
    val pause = pause_after(before)
    val () = r.retry := @{pause = pause, due = now + span_of(pause)}
in
    if before = RETRY_MS_MAX then
        RetryNothing()
    else if pause = RETRY_MS_MAX then
        RetryLong()
    else
        RetryNothing()
end

implement client_retry(r, now) = let
    val due = r.retry.due
in
    if client_is_lost(r) then
        RetryNothing()
    else
        case+ r.frame_wait of
        | WaitsForMemory() =>
            if due <= 0LL then
                pause_begun(r, now)
            else if now < due then
                RetryNothing()
            else let
                val () = r.retry.due := 0LL
                val () = r.frame_wait := WaitsNot()
                val () = r.expose_due := true
            in
                RetryNothing()
            end
        | WaitsForRoom() => RetryNothing()
        | WaitsForReturn() => RetryNothing()
        | WaitsNot() => RetryNothing()
end
