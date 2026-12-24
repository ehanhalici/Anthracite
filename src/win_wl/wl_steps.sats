(* How the messages of each interface change the state (win_wl/wl_client.sats), told to each other by the
   units that share the work: wl_client.dats measures a message and finds its object, wl_step_window.dats,
   wl_step_input.dats, wl_step_selection.dats and wl_step_frames.dats say what it means. Pure.

   n events are queued and m words written before a step; it answers how many there are after it, never more
   than the room client_step has made sure of. *)
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "win/input.sats"
staload "win/keymap.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_wire.sats"

(* The words one message writes at most, or one act of the program. *)
stadef STEP_WORDS = 112

macdef STEP_WORDS = 112

sortdef events_before = {n:nat | n + EVENT_ROOM <= EVENTS}
sortdef words_before = {m:nat | m + STEP_WORDS <= OUTPUT_WORDS}

typedef Progress(n:int,m:int) = [n2,m2:int |
    n <= n2;
    n2 <= n + EVENT_ROOM;
    m <= m2;
    m2 <= m + STEP_WORDS
] @{
    events = int(n2),
    written = int(m2),
    step = Step
}

(* What a step writes, at most k words. *)
typedef Written(m:int,k:int) = [r:int | m <= r; r <= m + k] int(r)

(* The z words from word s of the input on: a message for the object. *)
typedef MessageAt(s:int,z:int) = @{
    at = int(s),
    words = int(z),
    object = Word,
    event = natLt(65536)
}

typedef Message = [s:nat; z:int | z >= 2; 4 * s + 4 * z <= INPUT_BYTES] MessageAt(s, z)

(* ---- What the steps share ---- *)

(* Nothing but the state changed. *)
fun stepped{n:events_before}{m:words_before}(n: int(n), m: int(m)):<> Progress(n, m)
fun stepped_to
    {n:events_before}
    {m:words_before}
    {n2,m2:int | n <= n2; n2 <= n + EVENT_ROOM; m <= m2; m2 <= m + STEP_WORDS}
(n: int(n), m: int(m), events: int(n2), written: int(m2)):<> Progress(n, m)
(* The shell has something to do. *)
fun stepped_for{n:events_before}{m:words_before}(n: int(n), m: int(m), step: Step):<> Progress(n, m)
(* The message is not what its interface has. *)
fun malformed{n:events_before}{m:words_before}(
    r: &Client >> _,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)

(* The word k of the message. *)
fun word_in{s,z:nat | 4 * s + 4 * z <= INPUT_BYTES}{k:nat | k < z}(
    r: &Client,
    message: MessageAt(s, z),
    k: int(k)
):<> Word
(* The text or array whose count is word k: where its bytes are in the input and how many; ~1 of them when it
   reaches past the message. *)
fun bytes_in{s,z:nat | 4 * s + 4 * z <= INPUT_BYTES}{k:nat | k < z}(
    r: &Client,
    message: MessageAt(s, z),
    k: int(k)
):<> [b:nat; n:int | n >= ~1; b <= INPUT_BYTES; b + n <= INPUT_BYTES] @(int(b), int(n))

(* An event more, that typed the bytes the text of its place holds. *)
fun event_put{n:nat | n < EVENTS}(
    r: &Client >> _,
    n: int(n),
    raw: ToldEvent,
    typed: natLt(KEY_TEXT_BYTES)
):<!wrt> int(n + 1)
(* The program is asked for the contents of a selection, to write them into a pipe. *)
fun event_bytes_asked{n:nat | n < EVENTS}(
    r: &Client >> _,
    n: int(n),
    which: SelectionName
):<!wrt> int(n + 1)
(* One that is of its kind and nothing else. *)
fun event_bare(kind: EvKind):<> ToldEvent

(* ---- By interface ---- *)

fun step_registry{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_surface{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_output{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_wm_base{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_xdg_surface{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_toplevel{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_decoration{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_fractional{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_seat{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_pointer{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_keyboard{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m),
    now: Instant
):<!wrt> Progress(n, m)
fun step_data_device{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_data_offer{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_data_source{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_primary_device{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_primary_offer{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_primary_source{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_buffer{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
(* The compositor gave something back: a frame that waited for that is to be drawn. *)
fun frame_returned(r: &Client >> _):<!wrt> void
fun step_buffer_params{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
fun step_feedback{n:events_before}{m:words_before}(
    r: &Client >> _,
    message: Message,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)

(* ---- What more than one of them does ---- *)

(* The size the window is to have next, from what was asked for and the scale; the program is told when it is
   not the one it was told of last. The frame shown stays when it has as many pixels as the next one is to
   have: no other comes for the same size, so what the compositor asked for is answered at once. *)
fun window_follow{m:nat | m + 13 <= OUTPUT_WORDS}(r: &Client >> _, m: int(m)):<!wrt> Written(m, 13)
(* The window has the size and the scale it is to have next, by the frame that is shown from the next commit on:
   the configure that asked for them is answered. *)
fun shape_taken{m:nat | m + 7 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    surface: Object(K_wl_surface)
):<!wrt> Written(m, 7)
(* The devices of the seat, as soon as it and what makes them are there. *)
fun seat_devices{m:nat | m + 8 <= OUTPUT_WORDS}(r: &Client >> _, m: int(m)):<!wrt> Written(m, 8)
(* The seat is gone, and every device of it. *)
fun seat_gone{n:events_before}{m:words_before}(
    r: &Client >> _,
    n: int(n),
    m: int(m)
):<!wrt> Progress(n, m)
(* What was offered and told through the devices of the seat is gone with them. *)
fun selections_gone{m:nat | m + 16 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m)
):<!wrt> Written(m, 16)
(* The compositor is told of a selection whose form is known. *)
fun selection_told{m:words_before}(
    r: &Client >> _,
    which: SelectionName,
    m: int(m)
):<!wrt> Written(m, STEP_WORDS)
(* The cursor over the window, when the pointer is there. *)
fun cursor_set{m:nat | m + 6 <= OUTPUT_WORDS}(r: &Client >> _, m: int(m)):<!wrt> Written(m, 6)
(* The key goes down, or types again: what it means is told, but for one that belongs to a sequence. *)
fun key_stroke{n:nat | n < EVENTS}(
    r: &Client >> _,
    n: int(n),
    key: KeyCode
):<!wrt> [k:int | n <= k; k <= n + 1] int(k)
(* There is a serial to offer a selection with. *)
fun serial_came(r: &Client >> _, serial: Word):<!wrt> void
