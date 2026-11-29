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

fun value{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    glyph: int,
    c: &OtClassDefBoundOf(m),
    atom: OtContextAtom
): int =
    case+ atom of
    | LiteralGlyph() => glyph
    | LiteralClass() => ot_classdef_value_bound{nb,m}(b, c, glyph)

(* Reads input[s+i], i < n, inside the c bytes: 4*(s+i+n) <= c; the pattern holds its words
   (at + 2*(i+n) <= length), so each is a proven read. *)
fun forward
    {nb,o,l,n,i,s,c,at,m:nat | o + l <= nb; 4 * (s + i + n) <= c; at + 2 * (i + n) <= l; m <= nb}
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
): bool =
    if n = 0 then
        true
    else let
        val expected = ot_u16n(b, ps, at + 2 * i)
        val actual = value(b, bufn_get32(input, start + i), c, atom)
    in
        if ine(expected, actual) then
            false
        else
            forward(n - 1, b, ps, at, input, start, c, atom, i + 1)
    end

(* Reads input[s-1-i], i < n, with i+n <= s and 4*s <= c. *)
fun backtrack
    {nb,o,l,n,i,s,c,at,m:nat | o + l <= nb; i + n <= s; 4 * s <= c; at + 2 * (i + n) <= l; m <= nb}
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
): bool =
    if n = 0 then
        true
    else let
        val expected = ot_u16n(b, ps, at + 2 * i)
        val actual = value(b, bufn_get32(input, start - 1 - i), c, atom)
    in
        if ine(expected, actual) then
            false
        else
            backtrack(n - 1, b, ps, at, input, start, c, atom, i + 1)
    end

fun unbound(): bool = let
    val () = println!("event=context_match status=rejected reason=pattern_outside_image")
in
    false
end

(* The pattern's three word runs are bound to its span once per match; a run outside it (never a
   validated pattern) is a logged no-match. *)
fun runs
    {nb,o,l,c,s,back,inp,look,m:nat |
        o + l <= nb;
        4 * (s + inp + look) <= c;
        back <= s;
        1 <= inp;
        m <= nb
    }
(
    b: !BufN(nb),
    ps: OtSpanAt(o, l),
    info: &OtContextInfoOf(m),
    p: OtContextPattern,
    input: !BufN(c),
    start: int(s),
    back: int(back),
    inp: int(inp),
    look: int(look),
    atom: OtContextAtom
): bool = let
    val ba = airlock_int(p.backAt)
    and ia = airlock_int(p.inputAt)
    and la = airlock_int(p.lookAt)
in
    if ba < 0 then
        unbound()
    else if ia < 0 then
        unbound()
    else if la < 0 then
        unbound()
    else if ba + 2 * back > ps.length then
        unbound()
    else if ia + 2 * (inp - 1) > ps.length then
        unbound()
    else if la + 2 * look > ps.length then
        unbound()
    else
        backtrack(back, b, ps, ba, input, start, info.backClass, atom, 0)
            andalso forward(inp - 1, b, ps, ia, input, start + 1, info.inputClass, atom, 0)
            andalso forward(look, b, ps, la, input, start + inp, info.lookClass, atom, 0)
end

fun matched_in{nb,c,k,s,m:nat | s < k; 4 * k <= c; m <= nb}(
    b: !BufN(nb),
    info: &OtContextInfoOf(m),
    p: OtContextPattern,
    input: !BufN(c),
    count: int(k),
    start: int(s),
    inputLimit: int,
    atom: OtContextAtom
): bool = let
    val back = airlock_int(p.backCount)
    and inp = airlock_int(p.inputCount)
    and look = airlock_int(p.lookCount)
    val ps = ot_span_lift(p.span)
in
    if ile(p.inputCount, inputLimit) then (
        if back >= 0 then (
            if look >= 0 then (
                if inp >= 1 then (
                    if back <= start then (
                        if inp <= count - start then (
                            if look <= count - start - inp then (
                                if ot_span_in(bufn_len(b), ps) then
                                    runs(b, ps, info, p, input, start, back, inp, look, atom)
                                else
                                    unbound()
                            ) else
                                false
                        ) else
                            false
                    ) else
                        false
                ) else
                    false
            ) else
                false
        ) else
            false
    ) else
        false
end

implement ot_context_atoms_match{nb,c,k,s,m}(b, info, p, input, count, start, inputLimit, atom) =
    matched_in{nb,c,k,s,m}(b, info, p, input, count, start, inputLimit, atom)
