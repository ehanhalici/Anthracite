staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/utf8/utf8.sats"

fun bidi_resolve_neutrals{w,s:nat}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(s, w)):<1> void
fun bidi_implicit_levels{w,s:nat}(work: !BidiWorkOf(w), seq: !BidiSequenceOf(s, w)):<!wrt> void

(* P2 through I2 for one paragraph. Layout applies L1/L2 separately per line. *)
(* links is LinksBroken when a stored link or pair of the paragraph is inconsistent; the
   caller rejects the text. base is the paragraph embedding level. *)
datatype BidiLinks =
    | LinksSound
    | LinksBroken

typedef BidiResolution = @{
    links = BidiLinks,
    base = BidiBase
}

fun bidi_links_sound(links: BidiLinks):<> bool

fun bidi_resolve{w:nat}(
    work: !BidiExplicitOf(w) >> BidiWorkOf(w),
    text: !ScalarText,
    brackets: !BidiBrackets,
    direction: ParagraphDirection
):<1> BidiResolution
