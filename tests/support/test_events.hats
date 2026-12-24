(* The event decoders on raw words, as a window backend hands them over: each word through its gate of
   win/event_words.sats. The includer has staloaded ingress/ingress.sats, win/input.sats,
   mem.sats and airlock.sats. *)
#ifndef ANTHRACITE_TEST_EVENTS_HATS
#define ANTHRACITE_TEST_EVENTS_HATS

staload "win/event_words.sats"

(* A word of this harness: the sum of 1 for shift, 4 for ctrl and 8 for alt. *)
fun mods_of_word(state: int): Mods = let
    val word = g0int2uint_int_uint(state)
in
    @{
        ctrl = g0uint_land(word, 4u) <> 0u,
        shift = g0uint_land(word, 1u) <> 0u,
        alt = g0uint_land(word, 8u) <> 0u
    }
end

fun resize_of_words{w,h:int}(w: int(w), h: int(h)): Event =
    ingress_resize_of(event_px_read(w), event_px_read(h))

fun pointer_of_words{b,x,y:int}(
    kind: EvKind,
    button: int(b),
    x: int(x),
    y: int(y),
    state: int
): Event =
    ingress_pointer_of(
        kind,
        event_button_read(button),
        event_px_read(x),
        event_px_read(y),
        mods_of_word(state)
    )

fun key_of_words{k,c,n:int}(
    code: int(k),
    letter: int(c),
    state: int,
    text: Buf,
    n: int(n)
): Event = let
    val b = buf_index_open(text)
    val count = event_text_count(bufn_capacity(b), n)
in
    ingress_key_of(event_key_read(code), event_letter_read(letter), mods_of_word(state), b, count)
end

fun filter_text_of(b: &Buf >> _, n: int): Nat = let
    val () = buf_index_var(b)
    val count = event_text_count(bufn_capacity(b), airlock_int(n))
    val w = ingress_filter_text(b, count)
    val () = buf_unindex_var(b)
in
    w
end

#endif
