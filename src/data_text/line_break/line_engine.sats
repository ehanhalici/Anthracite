staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/line_break/line_types.sats"

(* UAX #14 opportunities, not width-dependent wrapping. Index i is before
   source scalar i; n is the end-of-text mandatory boundary. *)
(* The map of a text of k scalars has k + 1 slots; Rejected when a token names a slot outside them. *)
datavtype LineBoundaries(k:int) =
      {k:nat} LineBoundariesMade(k) of LineBreakMapOf(k)
    | LineBoundariesRejected(k) of ()

fun line_boundaries{k:nat}(
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    emoji: !UnicodeDb,
    text: !ScalarTextOf(k)
):<1> LineBoundaries(k)
