(* The events of the window that wait to be taken, in the order they came. What fills it (the window function of Windows, the messages of Android)
   puts them in, also while Windows runs a message loop of its own, and the program takes them out one by one. No key
   and no button is ever left out: a full ring gets twice the room. Pure: no window, no call of Windows. *)
staload "mem.sats"
staload "win/input.sats"
staload "win/event_words.sats"

(* One event, as win/win_events.sats has it (RawEvent, whose file stands on the state this one is part of). *)
typedef WindowEvent = @{
    kind = EvKind,
    x = PxRead,
    y = PxRead,
    button = ButtonRead,
    mods = Mods,
    key = KeyCodeRead,
    letter = KeyCharRead
}

(* An event of the kind and nothing else to it; KindNone is no event. *)
fun event_bare(kind: EvKind):<> WindowEvent

(* What the key of an event typed: this many bytes. *)
typedef TypedCount = [n:nat | n <= KEY_TEXT_BYTES] int(n)

typedef RingSlot = @{
    event = WindowEvent,
    typed = TypedCount
}

(* The most events that can wait. *)
stadef RING_MAX = 8388608

(* The events: n of them from place h on, in c places that follow one another in a circle, and the text of the event at a
   place in the KEY_TEXT_BYTES bytes from KEY_TEXT_BYTES times it on. *)
datavtype EventRing =
    {l:addr}{c,h,n:nat | c <= RING_MAX; h < c; n <= c} EVENT_RING of (
        arrayptr(RingSlot, l, c),
        BufN(KEY_TEXT_BYTES * c),
        int(c),
        int(h),
        int(n)
    )

(* What became of an event that was put in. *)
datatype RingAnswer =
    | RingHas
    (* RING_MAX events wait already: this one does not *)
    | RingFull

fun ring_make{c:pos | c <= RING_MAX}(room: int(c)):<1> EventRing
fun ring_free(ring: EventRing):<1> void
fun ring_count(ring: !EventRing):<> [n:nat] int(n)

(* The event is the last one from now on; KindNone changes nothing. A motion takes the place of a motion that is the last
   one, and a new size that of a size: only where the pointer or the edge is now counts. *)
fun ring_push(ring: !EventRing >> _, event: WindowEvent):<1> RingAnswer
(* The same for a key and the bytes it typed, the first ones of text. *)
fun ring_push_key{m,n:nat | n <= m; n <= KEY_TEXT_BYTES}(
    ring: !EventRing >> _,
    event: WindowEvent,
    text: !BufN(m),
    typed: int(n)
):<1> RingAnswer

(* Takes the first event out, its text into text; KindNone when none waits. *)
fun ring_take(ring: !EventRing >> _, text: !BufN(KEY_TEXT_BYTES)):<!wrt> RingSlot
