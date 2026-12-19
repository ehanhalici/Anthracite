#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"

(* The limits are valid when each is a uint16 and the input sequence is not empty. The input limit is parsed
   here once: valid carries its typed value, 1 .. 65535, and the value 1 otherwise. *)
typedef LimitsRead = [b:bool][k:pos | k <= 65535] @{
    valid = bool(b),
    input = int(k)
}

fn limits_read(limits: OtContextLimits):<1> LimitsRead = let
    val input = airlock_int(limits.input)
in
    if input < 1 then
        @{valid = false, input = 1}
    else if input > WORD16_MAX_VALUE then
        @{valid = false, input = 1}
    else if ige(limits.back, 0)
        andalso ile(limits.back, WORD16_MAX_VALUE)
        andalso ige(limits.look, 0)
        andalso ile(limits.look, WORD16_MAX_VALUE)
    then
        @{valid = true, input = input}
    else
        @{valid = false, input = 1}
end

(* A byte budget over a type's size: the plain (checked) quotient, as the size is not known
   positive to the solver. *)
fn per_size(budget: llint, size: llint):<> llint = budget / size

(* The byte arithmetic of the budget is proven in 64 bits: the source columns are three natural
   count-times-size charges (foundation/mem_bytes.sats; a sum past MEM_BYTES_MAX, which no count
   reaches, is held there), the window and ligature terms are uint16 products, so the rest after
   them lies far inside 64 bits. A negative rest gives no frame (its quotient by the frame size is
   at most 0), so it is the capacity fault at once. Only the two quotients by a type's size stay
   the plain division: the solver does not know that a size is positive. *)
fn budget{n:nat}(
    needed: int(n),
    limits: OtContextLimits,
    input: [k:pos | k <= 65535] int(k)
):<1> GlyphSubstitutionCapacity = let
    val columns = llint_add(
        llint_add(
            llint_of_any_int(g0uint2int_size_int(sizeof<GlyphCore>)),
            llint_of_any_int(g0uint2int_size_int(sizeof<GlyphLinks>))
        ),
        llint_of_any_int(g0uint2int_size_int(sizeof<GlyphPosition>))
    )
    val source = mem_bytes_add(
        mem_bytes_add(
            mem_bytes_array(needed, sizeof<GlyphCore>),
            mem_bytes_array(needed, sizeof<GlyphLinks>)
        ),
        mem_bytes_array(needed, sizeof<GlyphPosition>)
    )
    val window = llint_mul(
        llint_add(
            llint_add(g1int2int_int_llint(limits.back), g1int2int_int_llint(limits.input)),
            g1int2int_int_llint(limits.look)
        ),
        8LL
    )
    val ligature = llint_mul(g1int2int_int_llint(limits.input), 12LL)
    (* A uint16 Multiple sequence has at most 65,535 outputs. Account for
     the output buffer's power-of-two growth, plus old/new copy overlap. *)
    val remaining = llint_sub(
        llint_sub(
            llint_sub(llint_sub(g1int2int_int_llint(GLYPH_ALLOCATION_BYTES_LIMIT), source), window),
            ligature
        ),
        524288LL
    )
in
    if remaining < 0LL then
        @{status = GlyphPassCapacity(), rows = 0, frames = 0, slots = 0, input = input}
    else let
        val columnBudget = llint_ndiv(remaining, 2LL)
        and contextBudget = llint_ndiv(remaining, 2LL)
        val frameBytes =
            llint_mul(llint_of_any_int(g0uint2int_size_int(sizeof<GlyphSubstitutionFrame>)), 2LL)
        val rows = per_size(columnBudget, llint_mul(columns, 2LL))
        val frames = per_size(llint_ndiv(contextBudget, 2LL), frameBytes)
        and slots = llint_ndiv(llint_ndiv(contextBudget, 2LL), 16LL)
    in
        if rows < g1int2int_int_llint(needed) orelse frames < 1LL orelse slots < 1LL then
            @{status = GlyphPassCapacity(), rows = 0, frames = 0, slots = 0, input = input}
        else
            @{
                status = GlyphPassApplied(),
                rows = airlock_i32(rows),
                frames = airlock_i32(frames),
                slots = airlock_i32(slots),
                input = input
            }
    end
end

implement glyph_substitution_capacity(run, limits) = let
    val read = limits_read(limits)
in
    if not(read.valid) then
        @{status = GlyphPassReference(), rows = 0, frames = 0, slots = 0, input = read.input}
    else
        budget(glyph_run_capacity(run), limits, read.input)
end

implement glyph_substitution_capacity_for(limits) = let
    val read = limits_read(limits)
in
    if not(read.valid) then
        @{status = GlyphPassReference(), rows = 0, frames = 0, slots = 0, input = read.input}
    else
        budget(0, limits, read.input)
end
