#ifndef ANTHRACITE_BYTE_OR_ZERO_HATS
#define ANTHRACITE_BYTE_OR_ZERO_HATS

(* The byte of an owned input at p; one at or past its capacity reads as 0 (a truncated file fails
   its own validation). *)
fn byte_or_zero{c,p:nat}(src: !BufN(c), p: int(p)):<> [v:nat | v < 256] int(v) =
    if p < bufn_capacity(src) then
        bufn_get(src, p)
    else
        0

#endif
