staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"

fun bidi_weak_marks{w,s:nat}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(s, w)): void
fun bidi_weak_numbers{w,s:nat}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(s, w)): void
fun bidi_weak_latin{w,s:nat}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(s, w)): void
