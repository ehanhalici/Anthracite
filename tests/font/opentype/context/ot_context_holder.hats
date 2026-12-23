staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"
staload "font/opentype/context/ot_context_holder.sats"
#include "font/opentype/tables/opentype_doors.hats"
#include "font/opentype/ot_query_window.hats"

fun ot_context_matched{f:bool}(outcome: OtContextOutcomeOf(f)): bool =
    case+ outcome of
    | ContextMatched() => true
    | ContextMissed() => false
    | ContextSetOutside() => false
    | ContextRuleOutside() => false

fun ot_context_parse{kind:int}{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    glyphs: int,
    lookups: int,
    domain: OtLayoutDomain(kind),
    mode: OtContextMode
): OtContextRead(kind) = let
    val g = ot_glyph_domain_of(glyphs)
    val l = airlock_int(lookups)
in
    if g < 1 then
        ContextRejected(ot_error(OtGlyphDomain(), span))
    else if l < 0 then
        ContextRejected(ot_error(OtReference(), span))
    else if l > 65535 then
        ContextRejected(ot_error(OtReference(), span))
    else (
        case+ ot_context_parse_bound(b, span, g, l, domain, mode) of
        | ~ContextBoundRejected(e) => ContextRejected(e)
        | ~ContextBoundAccepted(p, limits) =>
            ContextAccepted(OtContextProgram(bufn_capacity(b), limits, p))
    )
end

fun ot_context_unmatched{kind:int}{m:nat}(
    p: !OtContextProgramOf(kind, m)
): OtContextMatch(kind) = let
    val+ OtContextProgramAt(info, domain, cache) = p
in
    ot_context_missing{kind}{0}(domain)
end

(* The program was bound to the first m bytes of its image: the one comparison of a query. A program
   read with fewer bytes answers a no-match. *)
fun ot_context_match_bounded_n{kind:int}{n,c:nat}(
    b: !BufN(n),
    program: !OtContextProgram(kind),
    input: !BufN(c),
    count: int,
    start: int,
    inputLimit: int
): OtContextMatch(kind) = let
    val+ OtContextProgram(m, limits, inner) = program
in
    if m <= bufn_capacity(b) then (
        case+ ot_query_window(input, count, start) of
        | ~OtQueryWindowFits(k, s) => let
                val w = airlock_int(inputLimit)
            in
                if w < 0 then
                    ot_context_unmatched(inner)
                else if w > k - s then
                    ot_context_unmatched(inner)
                else
                    ot_context_match_bounded_at(b, inner, input, k, s, w)
            end
        | ~OtQueryWindowOutside() => ot_context_unmatched(inner)
    ) else
        ot_context_unmatched(inner)
end

(* The input is everything after start. *)
fun ot_context_match_n{kind:int}{n,c:nat}(
    b: !BufN(n),
    program: !OtContextProgram(kind),
    input: !BufN(c),
    count: int,
    start: int
): OtContextMatch(kind) = ot_context_match_bounded_n(b, program, input, count, start, count - start)

fun ot_context_limits_n{kind:int}{nb:nat}(
    b: !BufN(nb),
    program: !OtContextProgram(kind)
): OtContextLimits = let
    val+ OtContextProgram(m, limits, inner) = program
in
    if m <= bufn_capacity(b) then
        limits
    else
        @{back = 0, input = 0, look = 0}
end

fun ot_context_limits{kind:int}(b: !Buf, program: !OtContextProgram(kind)): OtContextLimits = let
    val () = buf_index_borrow(b)
    val limits = ot_context_limits_n(b, program)
    val () = buf_unindex_borrow(b)
in
    limits
end

fun ot_context_dispose{kind:int}(program: OtContextProgram(kind)): void = let
    val+ ~OtContextProgram(m, limits, inner) = program
in
    ot_context_dispose_of(inner)
end
