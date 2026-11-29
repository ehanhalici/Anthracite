staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

(* One word per sequence position: the closing position of an opening
   bracket, ~1 elsewhere. The capacity covers the s words. *)
fun bidi_bracket_pairs{w,s:nat}(
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w)
): [c:nat | 4 * s <= c] BufN(c)
(* false when a stored closing position lies outside the sequence. *)
fun bidi_resolve_brackets{w,s:nat}(
    data: !BidiBrackets,
    text: !ScalarText,
    work: !BidiWorkOf(w),
    seq: !BidiSequenceOf(s, w)
): bool
