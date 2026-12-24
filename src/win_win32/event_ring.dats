#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win_win32/event_ring.sats"
#include "mem_array.hats"

macdef RING_MAX = 8388608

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

fn slot_bare(event: WindowEvent):<> RingSlot = @{event = event, typed = 0}

implement ring_make(room) =
    EVENT_RING(
        mem_array_make_elt<RingSlot>(i2sz(room), slot_bare(event_bare(KindNone()))),
        bufn_make(KEY_TEXT_BYTES * room),
        room,
        0,
        0
    )

implement ring_free(ring) = let
    val+ ~EVENT_RING(slots, texts, room, _, _) = ring
    val () = mem_array_free<RingSlot>(slots, i2sz(room))
in
    bufn_free(texts)
end

implement ring_count(ring) = let
    val+ EVENT_RING(_, _, _, _, count) = ring
in
    count
end

(* ---- The circle ---- *)

(* The place of the event number i from the first one on. *)
fn place_of{c,h,i:nat | c <= RING_MAX; h < c; i <= c}(
    room: int(c),
    first: int(h),
    i: int(i)
):<> [k:nat | k < c] int(k) = let
    val k = first + i
in
    if k < room then k else k - room
end

(* The events from number i on go into a wider ring, where the first one is at place 0. *)
fun events_moved{l1,l2:addr}{c,d,h,n,i:nat | c <= d; d <= RING_MAX; h < c; n <= c; i <= n} .<n-i>. (
    slots: !arrayptr(RingSlot, l1, c),
    texts: !BufN(KEY_TEXT_BYTES * c),
    room: int(c),
    first: int(h),
    count: int(n),
    wide_slots: !arrayptr(RingSlot, l2, d),
    wide_texts: !BufN(KEY_TEXT_BYTES * d),
    i: int(i)
):<!wrt> void =
    if i < count then let
        val k = place_of(room, first, i)
        val () = wide_slots[i] := slots[k]
        val () =
            bufn_copy(wide_texts, KEY_TEXT_BYTES * i, texts, KEY_TEXT_BYTES * k, KEY_TEXT_BYTES)
    in
        events_moved(slots, texts, room, first, count, wide_slots, wide_texts, i + 1)
    end else
        ()

(* A ring with room for one event more, unless it is as wide as one gets. *)
fn ring_widened(ring: !EventRing >> _):<1> void = let
    val+ @EVENT_RING(slots, texts, room, first, count) = ring
in
    if count < room then
        fold@(ring)
    else if room > RING_MAX / 2 then
        fold@(ring)
    else let
        val wide = 2 * room
        val wide_slots = mem_array_make_elt<RingSlot>(i2sz(wide), slot_bare(event_bare(KindNone())))
        val wide_texts = bufn_make(KEY_TEXT_BYTES * wide)
        val () = events_moved(slots, texts, room, first, count, wide_slots, wide_texts, 0)
        val () = mem_array_free<RingSlot>(slots, i2sz(room))
        val () = bufn_free(texts)
        val () = slots := wide_slots
        val () = texts := wide_texts
        val () = room := wide
        val () = first := 0
    in
        fold@(ring)
    end
end

(* ---- In ---- *)

fn takes_the_place(event: WindowEvent, last: WindowEvent):<> bool =
    is_kind_ev(event.kind, last.kind)
        andalso (is_kind_ev(event.kind, KindMotion()) orelse is_kind_ev(event.kind, KindResize()))

(* Whether the last event is of the kind of this one, and gives way to it. *)
fn last_replaced(ring: !EventRing >> _, slot: RingSlot):<!wrt> bool = let
    val+ @EVENT_RING(slots, _, room, first, count) = ring
in
    if count > 0 then let
        val k = place_of(room, first, count - 1)
        val last = slots[k]
        val gives_way = takes_the_place(slot.event, last.event)
        val () = if gives_way then slots[k] := slot else ()
    in
        fold@(ring);
        gives_way
    end else let
        prval () = fold@(ring)
    in
        false
    end
end

fn slot_put{m,n:nat | n <= m; n <= KEY_TEXT_BYTES}(
    ring: !EventRing >> _,
    event: WindowEvent,
    text: !BufN(m),
    typed: int(n)
):<1> RingAnswer = let
    val () = ring_widened(ring)
    val+ @EVENT_RING(slots, texts, room, first, count) = ring
in
    if count < room then let
        val k = place_of(room, first, count)
        val () = slots[k] := @{event = event, typed = typed}
        val () = bufn_copy(texts, KEY_TEXT_BYTES * k, text, 0, typed)
        val () = count := count + 1
    in
        fold@(ring);
        RingHas()
    end else let
        prval () = fold@(ring)
    in
        RingFull()
    end
end

(* An event without a text. *)
fn slot_put_bare(ring: !EventRing >> _, slot: RingSlot):<1> RingAnswer = let
    val () = ring_widened(ring)
    val+ @EVENT_RING(slots, _, room, first, count) = ring
in
    if count < room then let
        val () = slots[place_of(room,first,count)] := slot
        val () = count := count + 1
    in
        fold@(ring);
        RingHas()
    end else let
        prval () = fold@(ring)
    in
        RingFull()
    end
end

implement ring_push(ring, event) =
    if is_kind_ev(event.kind, KindNone()) then
        RingHas()
    else let
        val slot = slot_bare(event)
    in
        if last_replaced(ring, slot) then
            RingHas()
        else
            slot_put_bare(ring, slot)
    end

implement ring_push_key(ring, event, text, typed) = slot_put(ring, event, text, typed)

(* ---- Out ---- *)

implement ring_take(ring, text) = let
    val+ @EVENT_RING(slots, texts, room, first, count) = ring
in
    if count > 0 then let
        val slot = slots[first]
        val () = bufn_copy(text, 0, texts, KEY_TEXT_BYTES * first, slot.typed)
        val () = first := place_of(room, first, 1)
        val () = count := count - 1
    in
        fold@(ring);
        slot
    end else let
        prval () = fold@(ring)
    in
        slot_bare(event_bare(KindNone()))
    end
end
