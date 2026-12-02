#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"

(* The limits are valid when each is a uint16 and the input sequence is not empty. The input limit is parsed
   here once: valid carries its typed value, 1 .. 65535, and the value 1 otherwise. *)
typedef LimitsRead = [b:bool][k:pos | k <= 65535] @{
    valid = bool(b),
    input = int(k)
}

fun limits_read(limits: OtContextLimits): LimitsRead = let
    val input = airlock_int(limits.input)
in
    if input >= 1 then (
        if input <= WORD16_MAX_VALUE then (
            if ige(limits.back, 0)
                andalso ile(limits.back, WORD16_MAX_VALUE)
                andalso ige(limits.look, 0)
                andalso ile(limits.look, WORD16_MAX_VALUE)
            then
                @{valid = true, input = input}
            else
                @{valid = false, input = 1}
        ) else
            @{valid = false, input = 1}
    ) else
        @{valid = false, input = 1}
end

fun budget(
    needed: int,
    limits: OtContextLimits,
    input: [k:pos | k <= 65535] int(k)
): GlyphSubstitutionCapacity = let
    val columns =
        g0int2int_int_llint(g0uint2int_size_int(sizeof<GlyphCore>))
            + g0int2int_int_llint(g0uint2int_size_int(sizeof<GlyphLinks>))
            + g0int2int_int_llint(g0uint2int_size_int(sizeof<GlyphPosition>))
    val source = g0int2int_int_llint(needed) * columns
    val window =
        (g0int2int_int_llint(limits.back)
            + g0int2int_int_llint(limits.input)
            + g0int2int_int_llint(limits.look))
            * 8LL
    val ligature = g0int2int_int_llint(limits.input) * 12LL
    (* A uint16 Multiple sequence has at most 65,535 outputs. Account for
     the output buffer's power-of-two growth, plus old/new copy overlap. *)
    val remaining =
        g0int2int_int_llint(GLYPH_ALLOCATION_BYTES_LIMIT)
            - source
            - window
            - ligature
            - 65536LL * 8LL
    val columnBudget = remaining / 2LL
    and contextBudget = remaining / 2LL
    val frameBytes = g0int2int_int_llint(g0uint2int_size_int(sizeof<GlyphSubstitutionFrame>)) * 2LL
    val rows = columnBudget / (columns * 2LL)
    val frames = (contextBudget / 2LL) / frameBytes
    and slots = (contextBudget / 2LL) / 16LL
in
    if rows < g0int2int_int_llint(needed) orelse frames < 1LL orelse slots < 1LL then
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
