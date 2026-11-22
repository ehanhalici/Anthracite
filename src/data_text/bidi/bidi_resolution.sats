staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/utf8/utf8.sats"
fun bidi_resolve_neutrals{w,s:nat}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(s)): void
fun bidi_implicit_levels{w,s:nat}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(s)): void
(* P2 through I2 for one paragraph. Layout applies L1/L2 separately per line. *)
fun bidi_resolve{w:nat}(work: !BidiWorkOf(w), text: !ScalarText, brackets: !BidiBrackets, direction: ParagraphDirection): int
