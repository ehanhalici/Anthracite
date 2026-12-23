#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"
#include "foundation/arith_strict.hats"

(* The input glyph is the pattern's word: the glyph itself, or the class it has. *)
fn atom_met{nb,m:nat | m <= nb}{g:int}(
    b: !BufN(nb),
    expected: natLte(65535),
    glyph: int(g),
    c: &OtClassDefBoundOf(m),
    atom: OtContextAtom
):<1> bool =
    case+ atom of
    | LiteralGlyph() => expected = glyph
    | LiteralClass() => expected = ot_classdef_value_bound_at{nb,m}(b, c, glyph)

(* Reads input[s+i] for the n words left, inside the c bytes: 4*(s+i+n) <= c; the pattern holds its
   words (at + 2*(i+n) <= length), so each is a proven read. *)
fun forward
    {nb,o,l,n,i,s,c,at,m:nat |
        o + l <= nb;
        o + l <= SZ_MAX;
        4 * (s + i + n) <= c;
        c <= SZ_MAX;
        at + 2 * (i + n) <= l;
        m <= nb
    }
    .<n>.
(
    n: int(n),
    b: !BufN(nb),
    ps: OtSpanAt(o, l),
    at: int(at),
    input: !BufN(c),
    start: int(s),
    c: &OtClassDefBoundOf(m),
    atom: OtContextAtom,
    i: int(i)
):<1> Bool =
    if n = 0 then
        true
    else let
        val expected = ot_u16_at(b, ps, at + 2 * i)
    in
        if atom_met(b, expected, bufn_get32(input, start + i), c, atom) then
            forward(n - 1, b, ps, at, input, start, c, atom, i + 1)
        else
            false
    end

(* Reads input[s-1-i] for the n words left, with i+n <= s and 4*s <= c. *)
fun backtrack
    {nb,o,l,n,i,s,c,at,m:nat |
        o + l <= nb;
        o + l <= SZ_MAX;
        i + n <= s;
        4 * s <= c;
        c <= SZ_MAX;
        at + 2 * (i + n) <= l;
        m <= nb
    }
    .<n>.
(
    n: int(n),
    b: !BufN(nb),
    ps: OtSpanAt(o, l),
    at: int(at),
    input: !BufN(c),
    start: int(s),
    c: &OtClassDefBoundOf(m),
    atom: OtContextAtom,
    i: int(i)
):<1> Bool =
    if n = 0 then
        true
    else let
        val expected = ot_u16_at(b, ps, at + 2 * i)
    in
        if atom_met(b, expected, bufn_get32(input, start - 1 - i), c, atom) then
            backtrack(n - 1, b, ps, at, input, start, c, atom, i + 1)
        else
            false
    end

(* The pattern's three word runs lie inside its span (its type): the window and the input limit are
   the only comparisons a match makes. *)
fn matched_in
    {nb,c,k,s,w,m:nat | s < k; s + w <= k; 4 * k <= c; c <= SZ_MAX; m <= nb}
    {ic:nat | ic <= 65535}
(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    p: OtContextPatternAt(nb, ic),
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int(w),
    atom: OtContextAtom
):<1> [r:bool | ~r || (1 <= ic && ic <= w)] bool(r) = let
    val ps = p.span
    and back = p.backCount
    and inp = p.inputCount
    and look = p.lookCount
    and ba = p.backAt
    and ia = p.inputAt
    and la = p.lookAt
in
    if inp > inputLimit then
        false
    else if inp < 1 then
        false
    else if back > start then
        false
    else if look > count - start - inp then
        false
    else if not(backtrack(back, b, ps, ba, input, start, info.backClass, atom, 0)) then
        false
    else if not(forward(inp - 1, b, ps, ia, input, start + 1, info.inputClass, atom, 0)) then
        false
    else
        forward(look, b, ps, la, input, start + inp, info.lookClass, atom, 0)
end

implement ot_context_atoms_match{nb,c,k,s,w,m}{ic}(
    b,
    info,
    p,
    input,
    count,
    start,
    inputLimit,
    atom
) = matched_in{nb,c,k,s,w,m}{ic}(b, info, p, input, count, start, inputLimit, atom)
