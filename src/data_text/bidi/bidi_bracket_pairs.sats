staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

(* One entry per sequence position: the closing position of an opening bracket, ~1 elsewhere (a
   typed column of s entries, released with mem_array_free at its size s). *)
fun bidi_bracket_pairs{w,s:nat}(
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w)
):<1> arrayptr(PosOf(s), s)
(* false when a stored closing position is not after its opening. *)
fun bidi_resolve_brackets{w,s:nat}(
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w)
):<1> bool
