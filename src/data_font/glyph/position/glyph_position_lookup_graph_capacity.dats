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

(* A byte budget over a type's size: the plain (checked) quotient, as the size is not known
   positive to the solver. *)
fn per_size(budget: llint, size: llint):<> llint = budget / size

(* The byte arithmetic is proven in 64 bits: at most 65535 lookups by 2^28 nodes of a size of
   an int, so every term lies far inside 64 bits. Only the quotient by the frame size stays the
   plain division: the solver does not know that a size is positive. *)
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
    val [z:int] size = llint_of_any_int(g0uint2int_size_int(sizeof<GlyphPosition>))
    val row = llint_add(size, 4LL)
    prval pr = mul_make{u,z + 4}()
    prval () = arith_mul_bound_lemma{268435456,2147483652}(pr)
    val cost = llint_add(
        llint_add(
            llint_add(llint_mul(cells, 12LL), llint_mul(lookups, 4LL)),
            llint_mul(nodes, row)
        ),
        llint_mul(window, 8LL)
    )
    val frameBytes =
        llint_mul(llint_of_any_int(g0uint2int_size_int(sizeof<GlyphPositionLookupGraphFrame>)), 2LL)
    val available = llint_sub(g1int2int_int_llint(GLYPH_ALLOCATION_BYTES_LIMIT), cost)
in
    if available < frameBytes then
        @{status = PositionCapacity(), cells = 0, frames = 0}
    else let
        val capacity = per_size(available, frameBytes)
        val more = llint_add(cells, 1LL)
        val frames: llint = if capacity < more then capacity else more
    in
        @{status = PositionReady(), cells = airlock_i32(cells), frames = airlock_i32(frames)}
    end
end

implement glyph_position_lookup_graph_capacity(lookups, meta, limits) = let
    val count = llint_of_any_int(lookups)
    val used = meta.used
in
    if count < 0LL then
        @{status = PositionReference(), cells = 0, frames = 0}
    else if count > 65535LL then
        @{status = PositionReference(), cells = 0, frames = 0}
    else if used > GLYPH_ALLOCATION_BYTES_LIMIT then
        @{status = PositionReference(), cells = 0, frames = 0}
    else if not(limits_valid(limits)) then
        @{status = PositionReference(), cells = 0, frames = 0}
    else
        budget(count, used, limits)
end
