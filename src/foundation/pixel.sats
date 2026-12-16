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
