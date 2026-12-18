(* Screen coordinates. A pixel coordinate, offset or extent is not a size (it may be negative), so
   it is not Sz; it has its own range class. Its bound is stated once where the value enters the
   program (the window size at the resize gate of ingress), never by a clamp in the code that uses
   it. With |v| <= 2^24 a sum or difference of up to 128 such values still fits an int, so the
   arithmetic on them is proven by the bound alone.

   Scroll offsets and document heights are not Px: rows times a line height can exceed 2^24. *)

stadef PX_MAX = 16777216

typedef Px = [v:int | ~PX_MAX <= v; v <= PX_MAX] int(v)
typedef PxNat = [v:nat | v <= PX_MAX] int(v)
typedef PxPos = [v:pos | v <= PX_MAX] int(v)

(* The same bounds as values, for the one run-time test that admits a coordinate. *)
macdef PX_MAX_VALUE = 16777216
macdef PX_MIN_VALUE = ~16777216

(* A sum of a few screen coordinates (a text width plus its paddings, an origin plus an extent): at
   most 8 * PX_MAX in size, so two of them still add without overflow. *)
stadef PX_SUM_MAX = 134217728

(* The same bound as a value, for the one run-time test that admits a stored extent. *)
macdef PX_SUM_MAX_VALUE = 134217728

typedef PxSum = [v:int | ~PX_SUM_MAX <= v; v <= PX_SUM_MAX] int(v)
typedef PxSumNat = [v:nat | v <= PX_SUM_MAX] int(v)
typedef PxSumPos = [v:pos | v <= PX_SUM_MAX] int(v)

(* The place of a pen that walks over drawn pieces (x along a crumb trail or after an inline
   formula, a formula's origin, y down the lines of a tip): at most 16 * PX_MAX (2^28) pixels
   either way; a place past it is cut there (pen_of, foundation/doc_pixel.sats; user-approved bound
   kind, 2026-12-18). A pen place plus a few window extents, or plus a place inside a formula (up
   to 96 * PX_MAX), fits an int. *)
stadef PEN_MAX = 16 * PX_MAX

typedef PenPos = [v:int | ~PEN_MAX <= v; v <= PEN_MAX] int(v)
