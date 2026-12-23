(* FreeType's vector length (freetype-2.14.3, src/base/fttrigon.c: FT_Vector_Length, called as
   FT_Hypot by the TrueType loader) as the same integer CORDIC: the vector is scaled up until its
   larger component fills 30 bits, turned onto the x axis by 22 pseudorotations with right shifts,
   and its x multiplied by the CORDIC shrink factor. The answer is FreeType's to the last bit,
   including the rounding errors of the shifts. *)
staload "foundation/arith.sats"

(* The largest component: the 16.16 entries of a component transform (an F2Dot14 word times 4). *)
stadef HYPOT_COMPONENT = 131072

(* The length of (a, b), exact on an axis. The bound is the algorithm's, not the length's (which is
   at most 185364): it is what the rotations prove of any vector. *)
fun ft_hypot
    {a,b:int |
        ~HYPOT_COMPONENT <= a;
        a <= HYPOT_COMPONENT;
        ~HYPOT_COMPONENT <= b;
        b <= HYPOT_COMPONENT
    }
(a: int(a), b: int(b)):<> [r:nat | r <= 262144] int(r)
