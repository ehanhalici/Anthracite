(* The one type of a decoded character: a number of the Unicode code space, 0..0x10FFFF. The UTF-8
   decoder proves it from the bytes (the lead byte bounds the second one), and every table gate
   proves it once when it reads a file, so a lookup, a normalization step or a column of a text
   never tests a scalar again. Surrogates are not excluded by the type: no consumer relies on their
   absence, and the table gates refuse them by value. *)
stadef UNICODE_SCALARS = 1114112

typedef UnicodeScalar = [c:nat | c < UNICODE_SCALARS] int(c)
(* A scalar, or ~1 for none. *)
typedef UnicodeScalarRead = [c:int | ~1 <= c; c < UNICODE_SCALARS] int(c)
