staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"

(* UAX #53 AMTRA, Unicode 18: NFD, then stable per-nonstarter-sequence
   promotion of MCM(220), MCM(230), shadda. CGJ/starter boundaries are kept.
   Output is a transient render view; original document bytes are untouched.
   Face-aware immediate-prefix composition belongs to the font layer. *)
(* Longest text the reordering accepts: its per-scalar buffers and cycle walks stay below the
   268435456 work/allocation cap ((268435456 - 16) / 5). A longer text is rejected (NormLength). *)
macdef ARABIC_MARKS_COUNT_LIMIT = 53687088

stadef ARABIC_MARKS_LIMIT = 53687088

fun arabic_marks_apply(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarText
):<1> ArabicMarkResult
fun arabic_marks_apply_range(
    data: !NormalizationData,
    mcm: !PropertyMap(9),
    source: !ScalarText,
    start: Nat,
    finish: Nat
):<1> ArabicMarkResult
