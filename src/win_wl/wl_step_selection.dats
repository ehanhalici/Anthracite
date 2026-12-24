(* The selections of a Wayland client: what other programs offer, and what the window does
   (win_wl/wl_client.sats, win_wl/wl_steps.sats). The clipboard and the primary selection speak through
   interfaces of their own that say the same; what they mean is told here once. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "win/input.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_requests.sats"
staload "win_wl/wl_steps.sats"
staload "win_wl/wl_wire.sats"

(* ---- Forms ---- *)

(* What the window asks for, the best first, and what it offers: the text forms are those of the X11 window
   (win_x11/x11_selection.sats). *)
#define TEXT_FORMS 6

fn form_name{k:pos | k <= TEXT_FORMS}(rank: int(k)):<> ShortText =
    if rank = 6 then
        "text/plain;charset=utf-8"
    else if rank = 5 then
        "UTF8_STRING"
    else if rank = 4 then
        "text/plain;charset=UTF-8"
    else if rank = 3 then
        "text/plain"
    else if rank = 2 then
        "TEXT"
    else
        "STRING"

#define PNG_FORM "image/png"

(* The rank of the form the text names, from k down; 0 for one the program does not read. *)
fun rank_of{b,n:nat | b + n <= INPUT_BYTES}{k:nat | k <= TEXT_FORMS} .<k>. (
    input: !InputBytes,
    b: int(b),
    n: int(n),
    k: int(k)
):<> natLte(TEXT_FORMS) =
    if k = 0 then
        0
    else if text_is(input, b, n, form_name(k)) then
        k
    else
        rank_of(input, b, n, k - 1)

fn form_of{b,n:nat | b + n <= INPUT_BYTES}(
    input: !InputBytes,
    b: int(b),
    n: int(n)
):<> SelectionForm =
    if text_is(input, b, n, PNG_FORM) then
        FormPng()
    else if rank_of(input, b, n, TEXT_FORMS) > 0 then
        FormText()
    else
        FormOther()

(* ---- The state of one ---- *)

implement selection_state(r, which) =
    case+ which of
    | OfClipboard() => r.clipboard
    | OfPrimary() => r.primary

implement selection_state_set(r, which, state) =
    case+ which of
    | OfClipboard() => r.clipboard := state
    | OfPrimary() => r.primary := state

(* The compositor knows that the window offers it. *)
fn is_told(r: &Client, which: SelectionName):<> bool =
    case+ which of
    | OfClipboard() => object_is(r.selections.clipboard_source)
    | OfPrimary() => object_is(r.selections.primary_source)

fn is_announcing(state: SelectionState):<> bool =
    case+ state.announcing of
    | AnnounceNothing() => state.forms_due
    | AnnounceText() => true
    | AnnouncePng() => true

implement selection_own(r, which) = let
    val state = selection_state(r, which)
in
    selection_state_set(
        r,
        which,
        @{
            own = true,
            forms_due = true,
            announcing = AnnounceNothing(),
            pastes = state.pastes,
            own_paste_due = state.own_paste_due
        }
    )
end

(* The window does not offer it any more. *)
fn selection_lost(r: &Client >> _, which: SelectionName):<!wrt> void = let
    val state = selection_state(r, which)
in
    selection_state_set(
        r,
        which,
        @{
            own = false,
            forms_due = false,
            announcing = AnnounceNothing(),
            pastes = state.pastes,
            own_paste_due = state.own_paste_due
        }
    )
end

implement selection_formed(r, which, form) = let
    val state = selection_state(r, which)
    val announcing = (
        case+ form of
        | FormPng() => AnnouncePng()
        | FormText() => AnnounceText()
        | FormOther() => AnnounceNothing()
    ): Announcing
in
    if state.own then
        selection_state_set(
            r,
            which,
            @{
                own = true,
                forms_due = false,
                announcing = announcing,
                pastes = state.pastes,
                own_paste_due = state.own_paste_due
            }
        )
    else
        ()
end

fn pastes_set(
    r: &Client >> _,
    which: SelectionName,
    pastes: natLte(PASTES_MAX),
    own_paste_due: bool
):<!wrt> void = let
    val state = selection_state(r, which)
in
    selection_state_set(
        r,
        which,
        @{
            own = state.own,
            forms_due = state.forms_due,
            announcing = state.announcing,
            pastes = pastes,
            own_paste_due = own_paste_due
        }
    )
end

implement selection_paste(r, which) = let
    val state = selection_state(r, which)
    val pastes = state.pastes
in
    if pastes < PASTES_MAX then
        pastes_set(r, which, pastes + 1, state.own_paste_due)
    else
        ()
end

implement selection_paste_begun(r, which) = let
    val state = selection_state(r, which)
    val pastes = state.pastes
in
    if pastes > 0 then
        pastes_set(r, which, pastes - 1, state.own_paste_due)
    else
        ()
end

implement selection_paste_own(r, which) = let
    val state = selection_state(r, which)
in
    pastes_set(r, which, state.pastes, true)
end

(* The window offers what the compositor was not told of for want of a serial: now there is one. *)
fn selection_with_serial(r: &Client >> _, which: SelectionName):<!wrt> void = let
    val state = selection_state(r, which)
in
    if ~state.own then
        ()
    else if is_told(r, which) then
        ()
    else
        selection_own(r, which)
end

implement serial_came(r, serial) = let
    val before = r.has_serial
    val () = r.serial := serial
    val () = r.has_serial := true
in
    if before then
        ()
    else let
        val () = selection_with_serial(r, OfClipboard())
    in
        selection_with_serial(r, OfPrimary())
    end
end

(* ---- What the window offers ---- *)

(* The forms of the text, from rank k down, go to put. *)
fun data_forms{k:nat | k <= TEXT_FORMS}{m:nat | m + 15 * k <= OUTPUT_WORDS} .<k>. (
    out: !OutputBytes,
    m: int(m),
    source: Object(K_wl_data_source),
    k: int(k)
):<!wrt> Written(m, 15 * k) =
    if k = 0 then
        m
    else let
        val m2 = wl_data_source_offer(out, m, source, form_name(k))
    in
        data_forms(out, m2, source, k - 1)
    end

fun primary_forms{k:nat | k <= TEXT_FORMS}{m:nat | m + 15 * k <= OUTPUT_WORDS} .<k>. (
    out: !OutputBytes,
    m: int(m),
    source: Object(K_zwp_primary_selection_source_v1),
    k: int(k)
):<!wrt> Written(m, 15 * k) =
    if k = 0 then
        m
    else let
        val m2 = zwp_primary_selection_source_v1_offer(out, m, source, form_name(k))
    in
        primary_forms(out, m2, source, k - 1)
    end

(* The compositor is told of the clipboard, by a source that has a form of each name. *)
fn clipboard_told{m:nat | m + STEP_WORDS <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    form: Announcing
):<!wrt> Written(m, STEP_WORDS) = let
    val manager = r.ids.data_manager
    val device = r.ids.data_device
    val before = r.selections.clipboard_source
in
    if ~object_is(manager) then
        m
    else if object_is(device) then let
        val source = object_new(r.table, IF_wl_data_source())
    in
        if object_is(source) then let
            val m2 = wl_data_device_manager_create_data_source(r.output, m, manager, source)
            val m3 = (
                case+ form of
                | AnnouncePng() => wl_data_source_offer(r.output, m2, source, PNG_FORM)
                | AnnounceText() => data_forms(r.output, m2, source, TEXT_FORMS)
                | AnnounceNothing() => m2
            ): Written(m, 94)
            val m4 = wl_data_device_set_selection(r.output, m3, device, source, r.serial)
            val () = r.selections.clipboard_source := source
            val () = object_gone(r.table, before)
        in
            if object_is(before) then
                wl_data_source_destroy(r.output, m4, before)
            else
                m4
        end else
            m
    end else
        m
end

fn primary_told{m:nat | m + STEP_WORDS <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    form: Announcing
):<!wrt> Written(m, STEP_WORDS) = let
    val manager = r.ids.primary_manager
    val device = r.ids.primary_device
    val before = r.selections.primary_source
in
    if ~object_is(manager) then
        m
    else if object_is(device) then let
        val source = object_new(r.table, IF_zwp_primary_selection_source_v1())
    in
        if object_is(source) then let
            val m2 =
                zwp_primary_selection_device_manager_v1_create_source(r.output, m, manager, source)
            val m3 = (
                case+ form of
                | AnnouncePng() =>
                    zwp_primary_selection_source_v1_offer(r.output, m2, source, PNG_FORM)
                | AnnounceText() => primary_forms(r.output, m2, source, TEXT_FORMS)
                | AnnounceNothing() => m2
            ): Written(m, 94)
            val m4 = zwp_primary_selection_device_v1_set_selection(
                r.output,
                m3,
                device,
                source,
                r.serial
            )
            val () = r.selections.primary_source := source
            val () = object_gone(r.table, before)
        in
            if object_is(before) then
                zwp_primary_selection_source_v1_destroy(r.output, m4, before)
            else
                m4
        end else
            m
    end else
        m
end

fn announced{m:words_before}(
    r: &Client >> _,
    which: SelectionName,
    form: Announcing,
    m: int(m)
):<!wrt> Written(m, STEP_WORDS) = let
    val () = selection_formed(r, which, FormOther())
in
    if ~r.has_serial then
        m
    else
        case+ which of
        | OfClipboard() => clipboard_told(r, m, form)
        | OfPrimary() => primary_told(r, m, form)
end

(* A selection is told of once. Without a serial, or without a seat, the window has it for itself: it is told
   of when there is one (selection_with_serial). *)
implement selection_told(r, which, m) = let
    val state = selection_state(r, which)
    val form = state.announcing
in
    case+ form of
    | AnnounceNothing() => m
    | AnnounceText() => announced(r, which, form, m)
    | AnnouncePng() => announced(r, which, form, m)
end

(* ---- What other programs offer ---- *)

(* The window had the selection for itself, and another program offers one now. *)
fn own_is_past(r: &Client, which: SelectionName):<> bool = let
    val state = selection_state(r, which)
in
    if ~state.own then
        false
    else if is_announcing(state) then
        false
    else
        ~is_told(r, which)
end

fn offer_dropped{m:nat | m + 2 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    offer: ObjectOr0(K_wl_data_offer)
):<!wrt> Written(m, 2) = let
    val () = object_gone(r.table, offer)
in
    if object_is(offer) then
        wl_data_offer_destroy(r.output, m, offer)
    else
        m
end

fn primary_offer_dropped{m:nat | m + 2 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    offer: ObjectOr0(K_zwp_primary_selection_offer_v1)
):<!wrt> Written(m, 2) = let
    val () = object_gone(r.table, offer)
in
    if object_is(offer) then
        zwp_primary_selection_offer_v1_destroy(r.output, m, offer)
    else
        m
end

(* The offer that stands from now on takes the place of the one before. The program is told when that was the
   window's own. *)
fn offer_stands{n:events_before}{m:words_before}{m2:int | m <= m2; m2 <= m + 2}(
    r: &Client >> _,
    which: SelectionName,
    offer: Word,
    n: int(n),
    m: int(m),
    written: int(m2)
):<!wrt> Progress(n, m) =
    if word_is(offer, 0) then
        stepped_to(n, m, n, written)
    else if own_is_past(r, which) then let
        val () = selection_lost(r, which)
        val n2 = event_put(r, n, event_bare(KindSelClear()), 0)
    in
        stepped_to(n, m, n2, written)
    end else
        stepped_to(n, m, n, written)

(* What was dragged over the window left it, or was let go: it is dropped nowhere here. *)
fn drag_ended{n:events_before}{m:words_before}(
    r: &Client >> _,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m) = let
    val offer = r.selections.dragged
    val () = r.selections.dragged := object_none(IF_wl_data_offer())
in
    stepped_to(n, m, n, offer_dropped(r, m, offer))
end

implement step_data_device{n}{m}(r, message, n, m) =
    if message.event = EV_wl_data_device_data_offer then (
        if message.words >= LEN_wl_data_device_data_offer then let
            val id = word_in(r, message, AT_wl_data_device_data_offer_id)
            (* no action: without a place in the table it is not known when a selection names it *)
            val _ = object_given(r.table, IF_wl_data_offer(), id)
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_data_device_selection then (
        if message.words >= LEN_wl_data_device_selection then let
            val id = word_in(r, message, AT_wl_data_device_selection_id)
            val before = r.selections.clipboard_offer
            val () = r.selections.clipboard_offer := object_known(r.table, IF_wl_data_offer(), id)
            val m2 = (
                if object_has(before, id) then
                    m
                else
                    offer_dropped(r, m, before)
            ): Written(m, 2)
        in
            offer_stands(r, OfClipboard(), id, n, m, m2)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_data_device_enter then (
        if message.words >= LEN_wl_data_device_enter then let
            val id = word_in(r, message, AT_wl_data_device_enter_id)
            val () = r.selections.dragged := object_known(r.table, IF_wl_data_offer(), id)
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_wl_data_device_leave then
        drag_ended(r, n, m)
    else if message.event = EV_wl_data_device_drop then
        drag_ended(r, n, m)
    else
        stepped(n, m)

implement step_primary_device{n}{m}(r, message, n, m) =
    if message.event = EV_zwp_primary_selection_device_v1_data_offer then (
        if message.words >= LEN_zwp_primary_selection_device_v1_data_offer then let
            val id = word_in(r, message, AT_zwp_primary_selection_device_v1_data_offer_offer)
            (* no action: without a place in the table it is not known when a selection names it *)
            val _ = object_given(r.table, IF_zwp_primary_selection_offer_v1(), id)
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_zwp_primary_selection_device_v1_selection then (
        if message.words >= LEN_zwp_primary_selection_device_v1_selection then let
            val id = word_in(r, message, AT_zwp_primary_selection_device_v1_selection_id)
            val before = r.selections.primary_offer
            val () =
                r.selections.primary_offer :=
                    object_known(r.table, IF_zwp_primary_selection_offer_v1(), id)
            val m2 = (
                if object_has(before, id) then
                    m
                else
                    primary_offer_dropped(r, m, before)
            ): Written(m, 2)
        in
            offer_stands(r, OfPrimary(), id, n, m, m2)
        end else
            malformed(r, n, m)
    ) else
        stepped(n, m)

(* An offer names its forms one by one: the best the program reads is kept (object_ranked). *)
implement step_data_offer(r, message, n, m) =
    if message.event <> EV_wl_data_offer_offer then
        stepped(n, m)
    else if message.words >= LEN_wl_data_offer_offer then let
        val @(b, bytes) = bytes_in(r, message, AT_wl_data_offer_offer_mime_type)
    in
        if bytes >= 0 then let
            val () = object_ranked(r.table, message.object, rank_of(r.input, b, bytes, TEXT_FORMS))
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    end else
        malformed(r, n, m)

implement step_primary_offer(r, message, n, m) =
    if message.event <> EV_zwp_primary_selection_offer_v1_offer then
        stepped(n, m)
    else if message.words >= LEN_zwp_primary_selection_offer_v1_offer then let
        val @(b, bytes) = bytes_in(r, message, AT_zwp_primary_selection_offer_v1_offer_mime_type)
    in
        if bytes >= 0 then let
            val () = object_ranked(r.table, message.object, rank_of(r.input, b, bytes, TEXT_FORMS))
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    end else
        malformed(r, n, m)

implement selection_receive(r, which) = let
    val m = r.written
in
    if m + STEP_WORDS > OUTPUT_WORDS then
        ReceiveLater()
    else
        case+ which of
        | OfClipboard() => let
                val offer = r.selections.clipboard_offer
                val rank = object_rank(r.table, offer)
            in
                if ~object_is(offer) then
                    ReceiveNothing()
                else if rank < 1 then
                    ReceiveNothing()
                else if rank <= TEXT_FORMS then let
                    val () = r.written := wl_data_offer_receive(r.output, m, offer, form_name(rank))
                in
                    ReceiveAsked()
                end else
                    ReceiveNothing()
            end
        | OfPrimary() => let
                val offer = r.selections.primary_offer
                val rank = object_rank(r.table, offer)
            in
                if ~object_is(offer) then
                    ReceiveNothing()
                else if rank < 1 then
                    ReceiveNothing()
                else if rank <= TEXT_FORMS then let
                    val () =
                        r.written := zwp_primary_selection_offer_v1_receive(
                            r.output,
                            m,
                            offer,
                            form_name(rank)
                        )
                in
                    ReceiveAsked()
                end else
                    ReceiveNothing()
            end
end

(* ---- What other programs ask of the window ---- *)

(* The contents are asked into the pipe that came, in the form the text at b names. *)
fn send_asked{n:events_before}{m:words_before}{b:nat; k:int | k >= ~1; b + k <= INPUT_BYTES}(
    r: &Client >> _,
    which: SelectionName,
    b: int(b),
    bytes: int(k),
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m) =
    if bytes >= 0 then let
        val () = r.asked_form := form_of(r.input, b, bytes)
        val () = r.asked_which := which
    in
        stepped_for(n, m, StepSend())
    end else
        malformed(r, n, m)

(* Another program offers one: the window does not any more. *)
fn source_cancelled{n:events_before}{m:words_before}{m2:int | m <= m2; m2 <= m + 2}(
    r: &Client >> _,
    which: SelectionName,
    n: int(n),
    m: int(m),
    written: int(m2)
):<!wrt> Progress(n, m) = let
    val () = selection_lost(r, which)
    val n2 = event_put(r, n, event_bare(KindSelClear()), 0)
in
    stepped_to(n, m, n2, written)
end

implement step_data_source(r, message, n, m) = let
    val source = r.selections.clipboard_source
in
    if message.event = EV_wl_data_source_send then (
        if message.words >= LEN_wl_data_source_send then let
            val @(b, bytes) = bytes_in(r, message, AT_wl_data_source_send_mime_type)
        in
            send_asked(r, OfClipboard(), b, bytes, n, m)
        end else
            malformed(r, n, m)
    ) else if message.event <> EV_wl_data_source_cancelled then
        stepped(n, m)
    else if object_is(source) then let
        val () = object_gone(r.table, source)
        val () = r.selections.clipboard_source := object_none(IF_wl_data_source())
        val m2 = wl_data_source_destroy(r.output, m, source)
    in
        source_cancelled(r, OfClipboard(), n, m, m2)
    end else
        stepped(n, m)
end

implement step_primary_source(r, message, n, m) = let
    val source = r.selections.primary_source
in
    if message.event = EV_zwp_primary_selection_source_v1_send then (
        if message.words >= LEN_zwp_primary_selection_source_v1_send then let
            val @(b, bytes) =
                bytes_in(r, message, AT_zwp_primary_selection_source_v1_send_mime_type)
        in
            send_asked(r, OfPrimary(), b, bytes, n, m)
        end else
            malformed(r, n, m)
    ) else if message.event <> EV_zwp_primary_selection_source_v1_cancelled then
        stepped(n, m)
    else if object_is(source) then let
        val () = object_gone(r.table, source)
        val () = r.selections.primary_source := object_none(IF_zwp_primary_selection_source_v1())
        val m2 = zwp_primary_selection_source_v1_destroy(r.output, m, source)
    in
        source_cancelled(r, OfPrimary(), n, m, m2)
    end else
        stepped(n, m)
end

implement selection_send_asked(r) = let
    val @(h, n) = r.queue
in
    if n < EVENTS then let
        val after = event_bytes_asked(r, n, r.asked_which)
    in
        r.queue := @(h, after)
    end else
        ()
end

(* ---- The devices ---- *)

fn data_device_made{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    seat: Object(K_wl_seat)
):<!wrt> Written(m, 4) = let
    val manager = r.ids.data_manager
in
    if object_is(r.ids.data_device) then
        m
    else if object_is(manager) then let
        val device = object_new(r.table, IF_wl_data_device())
    in
        if object_is(device) then let
            val () = r.ids.data_device := device
        in
            wl_data_device_manager_get_data_device(r.output, m, manager, device, seat)
        end else
            m
    end else
        m
end

fn primary_device_made{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    seat: Object(K_wl_seat)
):<!wrt> Written(m, 4) = let
    val manager = r.ids.primary_manager
in
    if object_is(r.ids.primary_device) then
        m
    else if object_is(manager) then let
        val device = object_new(r.table, IF_zwp_primary_selection_device_v1())
    in
        if object_is(device) then let
            val () = r.ids.primary_device := device
        in
            zwp_primary_selection_device_manager_v1_get_device(r.output, m, manager, device, seat)
        end else
            m
    end else
        m
end

implement seat_devices(r, m) = let
    val seat = r.ids.seat
in
    if object_is(seat) then let
        val m2 = data_device_made(r, m, seat)
    in
        primary_device_made(r, m2, seat)
    end else
        m
end

fn sources_dropped{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    held: SelectionObjects
):<!wrt> Written(m, 4) = let
    val clipboard = held.clipboard_source
    val primary = held.primary_source
    val m2 = (
        if object_is(clipboard) then
            wl_data_source_destroy(r.output, m, clipboard)
        else
            m
    ): Written(m, 2)
in
    if object_is(primary) then
        zwp_primary_selection_source_v1_destroy(r.output, m2, primary)
    else
        m2
end

fn devices_dropped{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    data_device: ObjectOr0(K_wl_data_device),
    primary_device: ObjectOr0(K_zwp_primary_selection_device_v1)
):<!wrt> Written(m, 4) = let
    val m2 = (
        if object_is(data_device) then
            wl_data_device_release(r.output, m, data_device)
        else
            m
    ): Written(m, 2)
in
    if object_is(primary_device) then
        zwp_primary_selection_device_v1_destroy(r.output, m2, primary_device)
    else
        m2
end

implement selections_gone(r, m) = let
    val held = r.selections
    val data_device = r.ids.data_device
    val primary_device = r.ids.primary_device
    val () = r.selections := @{
        clipboard_offer = object_none(IF_wl_data_offer()),
        primary_offer = object_none(IF_zwp_primary_selection_offer_v1()),
        dragged = object_none(IF_wl_data_offer()),
        clipboard_source = object_none(IF_wl_data_source()),
        primary_source = object_none(IF_zwp_primary_selection_source_v1())
    }
    val () = r.ids.data_device := object_none(IF_wl_data_device())
    val () = r.ids.primary_device := object_none(IF_zwp_primary_selection_device_v1())
    (* a new seat has serials of its own *)
    val () = r.has_serial := false
    val m = offer_dropped(r, m, held.clipboard_offer)
    val m = offer_dropped(r, m, held.dragged)
    val m = primary_offer_dropped(r, m, held.primary_offer)
    val () = object_gone(r.table, held.clipboard_source)
    val () = object_gone(r.table, held.primary_source)
    val () = object_gone(r.table, data_device)
    val () = object_gone(r.table, primary_device)
    val m = sources_dropped(r, m, held)
in
    devices_dropped(r, m, data_device, primary_device)
end
