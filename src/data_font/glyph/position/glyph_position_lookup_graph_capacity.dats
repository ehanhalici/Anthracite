#include "data_font/glyph/position/glyph_position_lookup_graph_internal.hats"
#include "foundation/arith_strict.hats"

(* The limits are uint16 values with a nonempty input; lookups and the used node count are tested
   where they are widened, in implement below. *)
fn limits_valid(limits: OtContextLimits):<1> bool =
    ige(limits.back, 0)
        andalso ile(limits.back, WORD16_MAX_VALUE)
        andalso ige(limits.input, 1)
        andalso ile(limits.input, WORD16_MAX_VALUE)
        andalso ige(limits.look, 0)
        andalso ile(limits.look, WORD16_MAX_VALUE)

(* The smaller of two positive counts: positive, at most the second. *)
fn smaller{a,b:pos}(a: llint(a), b: llint(b)):<> [f:pos | f <= b] llint(f) = if a < b then a else b

(* The byte arithmetic is proven in 64 bits: at most 65535 lookups by 2^28 nodes of a size of
   an int, so every term lies far inside 64 bits. The node row is the constant GLYPH_POSITION_BYTES
   and the quotient is by the constant frame size (GLYPH_POSITION_LOOKUP_FRAME_BYTES), both tested
   against the layout, so the solver knows every term. A budget with room for a frame bounds the
   cells (12 bytes each) and so the frames by the allocation limit: both are ints. *)
fn budget{l,u:nat | l <= 65535; u <= 268435456}(
    lookups: llint(l),
    used: int(u),
    limits: OtContextLimits
):<1> GlyphPositionLookupGraphCapacity = let
    val nodes = g1int2int_int_llint(used)
    prval pf = mul_make{l,u}()
    prval () = arith_mul_nat_bound{65535,268435456}(pf)
    val cells = llint_mul(lookups, nodes)
    val window = llint_add(
        llint_add(g1int2int_int_llint(limits.back), g1int2int_int_llint(limits.input)),
        g1int2int_int_llint(limits.look)
    )
    val row = llint_add(g1int2int_int_llint(GLYPH_POSITION_BYTES), 4LL)
    val cost = llint_add(
        llint_add(
            llint_add(llint_mul(cells, 12LL), llint_mul(lookups, 4LL)),
            llint_mul(nodes, row)
        ),
        llint_mul(window, 8LL)
    )
    val frameBytes = llint_mul(g1int2int_int_llint(GLYPH_POSITION_LOOKUP_FRAME_BYTES), 2LL)
    val available = llint_sub(g1int2int_int_llint(GLYPH_ALLOCATION_BYTES_LIMIT), cost)
in
    if available < frameBytes then
        @{status = PositionCapacity(), cells = 0, frames = 1}
    else let
        val capacity = llint_ndiv(available, frameBytes)
        val more = llint_add(cells, 1LL)
        val frames = smaller(capacity, more)
    in
        @{status = PositionReady(), cells = int_of_llint(cells), frames = int_of_llint(frames)}
    end
end

implement glyph_position_lookup_graph_capacity(lookups, meta, limits) = let
    val count = llint_of_any_int(lookups)
    val used = meta.used
in
    if count < 0LL then
        @{status = PositionReference(), cells = 0, frames = 1}
    else if count > 65535LL then
        @{status = PositionReference(), cells = 0, frames = 1}
    else if used > GLYPH_ALLOCATION_BYTES_LIMIT then
        @{status = PositionReference(), cells = 0, frames = 1}
    else if not(limits_valid(limits)) then
        @{status = PositionReference(), cells = 0, frames = 1}
    else
        budget(count, used, limits)
end
