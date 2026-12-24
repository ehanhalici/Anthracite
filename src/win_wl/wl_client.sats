(* The program as a client of a Wayland compositor: everything it knows of the connection, and how each
   message changes that. Pure: bytes come in and go out through two buffers here, and the shell
   (win_wl/wl_link.sats) alone reads and writes the socket.

   client_step takes the first message of the input: it changes the state, queues what the program is to be
   told, and writes the requests that answer it. It takes none while the queue or the output might not have
   room for what one message can cause, so nothing is ever dropped: the bytes wait in the socket. All memory is
   taken when the window opens. *)
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "win/event_words.sats"
staload "win/input.sats"
staload "win/key_symbol.sats"
staload "win/keymap.sats"
staload "win/typing.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_scale.sats"
staload "win_wl/wl_wire.sats"

(* ---- What the compositor has ---- *)

(* The objects of the program; every one is none until it is there. *)
typedef ClientObjects = @{
    registry = ObjectOr0(K_wl_registry),
    (* the answer to the last sync that is still to come *)
    sync = ObjectOr0(K_wl_callback),
    compositor = ObjectOr0(K_wl_compositor),
    shm = ObjectOr0(K_wl_shm),
    wm_base = ObjectOr0(K_xdg_wm_base),
    seat = ObjectOr0(K_wl_seat),
    pointer = ObjectOr0(K_wl_pointer),
    keyboard = ObjectOr0(K_wl_keyboard),
    data_manager = ObjectOr0(K_wl_data_device_manager),
    data_device = ObjectOr0(K_wl_data_device),
    primary_manager = ObjectOr0(K_zwp_primary_selection_device_manager_v1),
    primary_device = ObjectOr0(K_zwp_primary_selection_device_v1),
    decoration_manager = ObjectOr0(K_zxdg_decoration_manager_v1),
    viewporter = ObjectOr0(K_wp_viewporter),
    fractional_manager = ObjectOr0(K_wp_fractional_scale_manager_v1),
    shape_manager = ObjectOr0(K_wp_cursor_shape_manager_v1),
    shape_device = ObjectOr0(K_wp_cursor_shape_device_v1),
    surface = ObjectOr0(K_wl_surface),
    xdg_surface = ObjectOr0(K_xdg_surface),
    toplevel = ObjectOr0(K_xdg_toplevel),
    decoration = ObjectOr0(K_zxdg_toplevel_decoration_v1),
    viewport = ObjectOr0(K_wp_viewport),
    fractional = ObjectOr0(K_wp_fractional_scale_v1),
    cursor_surface = ObjectOr0(K_wl_surface),
    cursor_viewport = ObjectOr0(K_wp_viewport),
    cursor_buffer = ObjectOr0(K_wl_buffer),
    dmabuf = ObjectOr0(K_zwp_linux_dmabuf_v1),
    feedback = ObjectOr0(K_zwp_linux_dmabuf_feedback_v1)
}

(* A screen: the number of its global, its own scale, and whether the window is on it. *)
stadef SCREENS = 8

macdef SCREENS = 8

(* A scale as it is told, held at what no screen has; 0 is none. *)
stadef TOLD_SCALE_MAX = 65535

macdef TOLD_SCALE_MAX = 65535

typedef ToldScale = natLte(TOLD_SCALE_MAX)

typedef Screen = @{
    name = Word,
    output = ObjectOr0(K_wl_output),
    scale = ToldScale,
    entered = bool
}

vtypedef Screens = [l:addr] arrayptr(Screen, l, SCREENS)

(* ---- The window ---- *)

typedef Size = @{
    w = PxNat,
    h = PxNat
}

(* A size of the window as the compositor counts it, the scale, and the pixels it has at it. *)
typedef Geometry = @{
    w = Logical,
    h = Logical,
    scale = Scale,
    pixels = Size
}

(* A frame is shown at the size it was drawn at: the one shown last, or the one the window is to have next
   and the program was told of. A configure is acknowledged with the first frame that follows it. *)
typedef WindowShape = @{
    (* what the last configure of the toplevel asked for; 0 leaves the size to the program *)
    asked_w = LogicalOr0,
    asked_h = LogicalOr0,
    (* it is maximized, or fullscreen *)
    enlarged = bool,
    (* the size to go back to when it is enlarged no more and the size is left to the program; 0 is none *)
    kept_w = LogicalOr0,
    kept_h = LogicalOr0,
    (* there was a configure nothing answered yet, and its serial *)
    pending = bool,
    serial = Word,
    next = Geometry,
    shown = Geometry,
    (* a configure was acknowledged: a frame can be shown, and shown is one *)
    acked = bool,
    (* the size the program was told of last *)
    told = Size,
    (* the frame shown has the scale of the buffer told with it *)
    buffer_scale = [k:pos | k <= 8] int(k)
}

(* ---- The pointer ---- *)

(* One turn of the wheel is 7680 parts: 120 steps of 64 as a wheel tells it, or a length of 10 logical pixels
   in 768ths. What is counted of a frame is held at 64 turns either way. *)
stadef WHEEL_PARTS = 7680
stadef WHEEL_MAX = 491520

macdef WHEEL_PARTS = 7680
macdef WHEEL_MAX = 491520

typedef WheelParts = [v:int | ~WHEEL_MAX <= v; v <= WHEEL_MAX] int(v)

typedef PointerState = @{
    x = Px,
    y = Px,
    (* of the last enter; a cursor is set with it *)
    serial = Word,
    inside = bool,
    (* what the events up to the next frame turn the wheel by: told in steps, or as a length *)
    stepped = bool,
    steps = WheelParts,
    length = WheelParts,
    (* what was turned and is no event yet *)
    wheel = WheelParts,
    (* the buttons the program was told are down *)
    left = bool,
    middle = bool,
    right = bool
}

(* ---- The keyboard ---- *)

(* How long until a held key goes on typing, and between two of its strokes, in milliseconds. *)
stadef REPEAT_MS_MAX = 10000

macdef REPEAT_MS_MAX = 10000

typedef RepeatMs = natLte(REPEAT_MS_MAX)

typedef KeyboardState = @{
    state = ModifierState,
    layout = Nat,
    typing = Typing,
    delay = RepeatMs,
    (* 0: no key repeats *)
    period = RepeatMs,
    (* the key that goes on typing, and when it does next *)
    repeating = bool,
    key = KeyCode,
    due = Deadline
}

(* ---- Selections ---- *)

(* Which one: those of win/win.sats Selection. *)
datatype SelectionName =
    | OfClipboard
    | OfPrimary

(* What a selection holds, as far as a form goes: an image, or text. *)
datatype SelectionForm =
    | FormText
    | FormPng
    (* one the program does not have *)
    | FormOther

datatype Announcing =
    | AnnounceNothing
    | AnnounceText
    | AnnouncePng

(* The pastes of one selection that were asked for and have not begun. *)
stadef PASTES_MAX = 8

macdef PASTES_MAX = 8

typedef SelectionState = @{
    (* the window offers it *)
    own = bool,
    (* the program is to be asked for the contents, to know the forms it has *)
    forms_due = bool,
    (* the compositor is to be told *)
    announcing = Announcing,
    pastes = natLte(PASTES_MAX),
    (* the program is to be asked for the contents, to be pasted here *)
    own_paste_due = bool
}

typedef SelectionObjects = @{
    (* what other programs offer *)
    clipboard_offer = ObjectOr0(K_wl_data_offer),
    primary_offer = ObjectOr0(K_zwp_primary_selection_offer_v1),
    (* what is dragged over the window: nothing is dropped here *)
    dragged = ObjectOr0(K_wl_data_offer),
    (* what the window offers *)
    clipboard_source = ObjectOr0(K_wl_data_source),
    primary_source = ObjectOr0(K_zwp_primary_selection_source_v1)
}

(* ---- Frames ---- *)

(* The buffers a window is shown from in turn, one a row (win_wl/wl_surface.sats FRAME_PLACES). *)
stadef FRAME_ROWS = 4

macdef FRAME_ROWS = 4

typedef FrameRow = @{
    buffer = ObjectOr0(K_wl_buffer),
    size = Size,
    (* the compositor reads it: nothing may be drawn into it *)
    shown = bool
}

vtypedef Frames = [l:addr] arrayptr(FrameRow, l, FRAME_ROWS)

(* ---- Buffers of the graphics card ---- *)

(* How the pixels of one lie in memory: a 64-bit number in two words. *)
typedef Modifier = @{
    high = Word,
    low = Word
}

stadef MODIFIERS = 64

macdef MODIFIERS = 64

vtypedef Modifiers = [l:addr] arrayptr(Modifier, l, MODIFIERS)

(* The formats the compositor can take, 16 bytes a row: the format, four bytes of nothing, the modifier. *)
stadef FORMAT_TABLE_BYTES = 1048576

macdef FORMAT_TABLE_BYTES = 1048576

datavtype FormatTable =
    | FormatsNone of ()
    | {c:pos | c <= FORMAT_TABLE_BYTES}{n:nat | n <= c} FormatsAt of (BufN(c), int(n))

typedef CardState = @{
    (* the global: its number and its version, 0 when there is none *)
    name = Word,
    version = Nat,
    (* the format whose modifiers are gathered *)
    format = Word,
    (* the device the compositor draws with, and whether the formats that come are for it *)
    device = Modifier,
    for_device = bool,
    modifiers = natLte(MODIFIERS),
    (* all of it was told *)
    told = bool
}

(* ---- What the program is told ---- *)

stadef EVENTS = 256
stadef EVENT_ROOM = 4
stadef TEXTS_BYTES = 16384

macdef EVENTS = 256
macdef EVENT_ROOM = 4
macdef TEXTS_BYTES = 16384

(* What a KindSelReq wants the contents of the selection for. *)
datatype SelectionAsk =
    | AskNothing
    (* to tell the compositor in which forms they can be had *)
    | AskForm
    (* to paste them into the window that offers them *)
    | AskOwnPaste
    (* to write them into a pipe another program reads *)
    | AskBytes

(* An event in the program's words: the fields are those of RawEvent (win/win_events.sats), which this file
   cannot name, for the window's state is a part of that face. *)
typedef ToldEvent = @{
    kind = EvKind,
    x = PxRead,
    y = PxRead,
    button = ButtonRead,
    mods = Mods,
    key = KeyCodeRead,
    letter = KeyCharRead
}

(* An event, and how many bytes its key typed: they are at place * KEY_TEXT_BYTES of the texts. *)
typedef ClientEvent = @{
    raw = ToldEvent,
    typed = natLt(KEY_TEXT_BYTES),
    ask = SelectionAsk,
    (* of an ask other than AskNothing *)
    which = SelectionName
}

vtypedef Events = [l:addr] arrayptr(ClientEvent, l, EVENTS)

(* What a frame that could not be shown waits for. *)
datatype FrameWait =
    | WaitsNot
    (* the socket takes what is written already *)
    | WaitsForRoom
    (* the compositor gives something back: a buffer it has read, or the number of an object *)
    | WaitsForReturn
    (* there was no memory for it, or no descriptor, and the compositor has no buffer that it gives back
       before it gets another: only trying again tells *)
    | WaitsForMemory

(* The pauses before a frame is tried again, in milliseconds: each is twice the one before, up to the longest. *)
stadef RETRY_MS_FIRST = 250
stadef RETRY_MS_MAX = 4000

macdef RETRY_MS_FIRST = 250
macdef RETRY_MS_MAX = 4000

typedef FrameRetry = @{
    (* the last pause since a frame was shown, 0 when there was none *)
    pause = natLte(RETRY_MS_MAX),
    (* when it is over, 0 while none was begun *)
    due = Deadline
}

(* Why the connection is of no use any more. *)
datatype LostReason =
    | LostNot
    (* the compositor closed it *)
    | LostClosed
    | LostSocket
    (* a message no version of the protocol has *)
    | LostUnreadable
    (* the compositor says the program broke the protocol *)
    | LostProtocol
    (* a descriptor that belongs to a message did not come *)
    | LostDescriptors
    (* the compositor cannot read a buffer of the graphics card *)
    | LostImport

fun lost_reason_name(why: LostReason):<> string

(* What the compositor says of an error: the object, the number, and where in the input its words are. *)
typedef ErrorNote = @{
    object = Word,
    code = Word,
    at = natLte(INPUT_BYTES),
    bytes = natLte(INPUT_BYTES)
}

(* ---- The whole ---- *)

vtypedef Client = @{
    input = InputBytes,
    (* what is in it and not taken yet: from word s to byte e *)
    waiting = [s,e:nat | 4 * s <= e; e <= INPUT_BYTES] @(int(s), int(e)),
    output = OutputBytes,
    (* the words written to it, and the bytes of them that went out *)
    written = natLte(OUTPUT_WORDS),
    sent = Nat,
    table = ObjectTable,
    ids = ClientObjects,
    seat_name = Word,
    screens = Screens,
    fractional_scale = ToldScale,
    surface_scale = ToldScale,
    window = WindowShape,
    pointer = PointerState,
    keyboard = KeyboardState,
    map = Keymap,
    (* the serial of the last key or button, which a selection is offered with *)
    serial = Word,
    has_serial = bool,
    clipboard = SelectionState,
    primary = SelectionState,
    selections = SelectionObjects,
    frames = Frames,
    (* a frame could not be shown: another is to be drawn when this has come *)
    frame_wait = FrameWait,
    retry = FrameRetry,
    (* one can be, or what was drawn is of the past *)
    expose_due = bool,
    (* the cursor is to be drawn, or set again *)
    cursor_due = bool,
    cursor_scale = natLte(SCALE_MAX),
    card = CardState,
    modifiers = Modifiers,
    formats = FormatTable,
    (* the queue: its events h .. n - 1 wait *)
    events = Events,
    queue = [h,n:nat | h <= n; n <= EVENTS] @(int(h), int(n)),
    texts = BufN(TEXTS_BYTES),
    (* what the key that is being read typed *)
    stroke = BufN(KEY_TEXT_BYTES),
    resize_due = bool,
    (* what was pasted is there *)
    paste_came = bool,
    lost = LostReason,
    close_due = bool,
    error = ErrorNote,
    (* what a step leaves to the shell: how many bytes the file that came has, or what was asked for *)
    file_bytes = Nat,
    asked_form = SelectionForm,
    asked_which = SelectionName
}

fun client_make():<1> Client
fun client_free(client: Client):<1> void

(* ---- One message ---- *)

datatype Step =
    (* no whole message has come *)
    | StepIdle
    (* one has, but there is no room for what it can cause *)
    | StepBlocked
    | StepDone
    (* Done, and the shell has the next descriptor that came to deal with: *)
    (* a keyboard map of file_bytes *)
    | StepKeymap
    (* a pipe the contents of the selection are asked into, in asked_form *)
    | StepSend
    (* the formats of the graphics card, file_bytes of them *)
    | StepFormats
    (* one that came for an object that is gone *)
    | StepUnused
    (* Done, and there is something to tell: the compositor draws no title bar *)
    | StepUndecorated
    (* the connection is of no use any more (lost says why) *)
    | StepLost

(* now is when the bytes were read. *)
fun client_step(r: &Client >> _, now: Instant):<!wrt> Step

(* ---- The buffers ---- *)

(* Makes room at the end of the input: the bytes from the one answered on are free. *)
fun input_end(r: &Client >> _):<!wrt> natLte(INPUT_BYTES)
(* k more bytes were read there. *)
fun input_came{k:nat}(r: &Client >> _, k: int(k)):<!wrt> void
(* The bytes from .. to of the output are to go out. *)
fun output_waiting(r: &Client):<> [f,t:nat | f <= t; t <= OUTPUT_BYTES] @(int(f), int(t))
(* k of them went out. *)
fun output_sent{k:nat}(r: &Client >> _, k: int(k)):<!wrt> void
(* There is no room for what a message can cause: none is read before something went out. *)
fun output_is_full(r: &Client):<> bool
(* Nothing goes in or out from now on, and the window closes once what is queued was taken. The first reason
   stays. *)
fun client_lose(r: &Client >> _, why: LostReason):<!wrt> void
fun client_is_lost(r: &Client):<> bool

(* ---- Opening ---- *)

(* Asks for what the compositor has. *)
fun client_begin(r: &Client >> _):<!wrt> void
(* Everything asked for up to the last sync was answered. *)
fun client_synced(r: &Client):<> bool

(* What a window cannot be without. *)
datatype Lacking =
    | LackingNothing
    | LackingCompositor
    | LackingMemory
    | LackingShell

fun client_lacking(r: &Client):<> Lacking
(* The window, before it has a frame. *)
fun window_begin(r: &Client >> _):<!wrt> void
(* The compositor said what size it is to have. *)
fun window_configured(r: &Client):<> bool
(* The size it is to have. *)
fun window_size(r: &Client):<> @(PxPos, PxPos)
fun window_is_undecorated(r: &Client):<> bool
fun window_has_primary(r: &Client):<> bool

(* ---- What the program is told ---- *)

(* How many events wait, not more than are there. *)
fun events_waiting(r: &Client):<> Nat
(* The next one, and the bytes its key typed in text; KindNone when none waits. *)
fun event_take(r: &Client >> _, text: !BufN(KEY_TEXT_BYTES)):<!wrt> ClientEvent
(* A held key types again, when it is due and nothing else waits. *)
fun client_repeat(r: &Client >> _, now: Instant):<!wrt> void

(* What the pauses of a frame without memory came to. *)
datatype RetryNews =
    | RetryNothing
    (* the longest one begins for the first time *)
    | RetryLong

(* A frame that waits for memory is tried again when its pause is over; the pause begins here, for the refusal
   has no clock. *)
fun client_retry(r: &Client >> _, now: Instant):<!wrt> RetryNews
(* When a pause is over, 0 when there is none: only then does a wait end by itself for a frame. *)
fun retry_due(r: &Client):<> Deadline
(* The bytes of a paste are there, or it is known that there are none. *)
fun client_paste_came(r: &Client >> _):<!wrt> void
(* When a held key types next, 0 when none does. *)
fun repeat_due(r: &Client):<> Deadline
(* The map that came, or none: the common one is used then. *)
fun client_keymap(r: &Client >> _, map: Keymap):<1> void

(* ---- Selections ---- *)

fun selection_state(r: &Client, which: SelectionName):<> SelectionState
fun selection_state_set(r: &Client >> _, which: SelectionName, state: SelectionState):<!wrt> void
(* The window offers it from now on. *)
fun selection_own(r: &Client >> _, which: SelectionName):<!wrt> void
(* The form of the contents is known: the compositor is told of it. *)
fun selection_formed(r: &Client >> _, which: SelectionName, form: SelectionForm):<!wrt> void
(* One more paste, or one less. *)
fun selection_paste(r: &Client >> _, which: SelectionName):<!wrt> void
fun selection_paste_begun(r: &Client >> _, which: SelectionName):<!wrt> void
(* The program is to be asked for the contents, to be pasted here. *)
fun selection_paste_own(r: &Client >> _, which: SelectionName):<!wrt> void

datatype ReceiveFate =
    | ReceiveAsked
    (* no offer, or none in a form the program reads *)
    | ReceiveNothing
    (* there is no room for the request now *)
    | ReceiveLater

(* What another program offers is asked into a pipe, whose end to write goes out with the bytes that wait. *)
fun selection_receive(r: &Client >> _, which: SelectionName):<!wrt> ReceiveFate
(* After StepSend: the program is asked for the contents, for the pipe that came. *)
fun selection_send_asked(r: &Client >> _):<!wrt> void

(* ---- What waits for room in the output ---- *)

(* Writes what the state is due: selections to tell of, and the cursor. *)
fun client_settle(r: &Client >> _):<!wrt> void

(* ---- Memory and buffers ---- *)

(* A pool of the shared memory whose descriptor goes out with the bytes that wait; none when there is no
   room. *)
fun pool_make{n:pos | n <= I32_MAX}(r: &Client >> _, bytes: int(n)):<!wrt> ObjectOr0(K_wl_shm_pool)
fun pool_drop(r: &Client >> _, pool: ObjectOr0(K_wl_shm_pool)):<!wrt> void

(* The cursor of the program's own: only for a compositor without cursors to choose from. *)
stadef CURSOR_SIDE = 24

macdef CURSOR_SIDE = 24

(* Its side in pixels, at the largest scale. *)
stadef CURSOR_PIXELS_MAX = 192

macdef CURSOR_PIXELS_MAX = 192

typedef CursorPixels = [s:pos | s <= CURSOR_PIXELS_MAX] int(s)

(* The scale it is to be drawn at, 0 when it is not. *)
fun cursor_wanted(r: &Client):<> natLte(SCALE_MAX)
(* It is being drawn at that scale: it is not wanted again, whatever comes of it. *)
fun cursor_begun(r: &Client >> _, scale: Scale):<!wrt> void
(* It was drawn: the first bytes of the pool are a square of side pixels. *)
fun cursor_from_pool(
    r: &Client >> _,
    pool: ObjectOr0(K_wl_shm_pool),
    side: CursorPixels,
    scale: Scale
):<!wrt> void

(* ---- The graphics card ---- *)

(* Asks which buffers of a format it can take; false when it takes none. *)
fun card_ask(r: &Client >> _, format: Word):<!wrt> bool
(* The table of formats that came, or none when it is of no more use. *)
fun card_formats(r: &Client >> _, formats: FormatTable):<1> void
(* All of it was told. *)
fun card_told(r: &Client):<> bool
(* The modifier of number i, of those the compositor takes. *)
fun card_modifier_at(r: &Client, i: natLt(MODIFIERS)):<> Modifier
