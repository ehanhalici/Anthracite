(* The event decoders on raw words, as the C side hands them over: each word through its gate of
   ingress.sats. The includer has staloaded ingress/ingress.sats, core_platform/input.sats,
   mem.sats and airlock.sats. *)
#ifndef ANTHRACITE_TEST_EVENTS_HATS
#define ANTHRACITE_TEST_EVENTS_HATS

fun mods_of_word(state: int): Mods = ingress_mods_of(g0int2uint_int_uint(state))

fun resize_of_words{w,h:int}(w: int(w), h: int(h)): Event =
    ingress_resize_of(ingress_px_read(w), ingress_px_read(h))

fun pointer_of_words{b,x,y:int}(
    kind: EvKind,
    button: int(b),
    x: int(x),
    y: int(y),
    state: int
): Event =
    ingress_pointer_of(
        kind,
        ingress_button_read(button),
        ingress_px_read(x),
        ingress_px_read(y),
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
    val count = ingress_text_count(bufn_capacity(b), n)
in
    ingress_key_of(
        ingress_key_code_read(code),
        ingress_key_char_read(letter),
        mods_of_word(state),
        b,
        count
    )
end

fun filter_text_of(b: &Buf >> _, n: int): Nat = let
    val () = buf_index_var(b)
    val count = ingress_text_count(bufn_capacity(b), airlock_int(n))
    val w = ingress_filter_text(b, count)
    val () = buf_unindex_var(b)
in
    w
end

#endif
