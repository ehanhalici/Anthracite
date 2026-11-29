#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef FIRST_OUTPUT_INITIAL_BYTES = 4

staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_work.sats"

(* Word slot s .. s+n-1 of a table of c bytes: 4*(s+n) <= c is the proof. *)
fun fields{c,n,s:nat | 4 * (s + n) <= c} .<n>. (
    n: int(n),
    output: !BufN(c),
    slot: int(s),
    at: int
): void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(output, slot, at)
    in
        fields(n - 1, output, slot + 1, iadd(at, 2))
    end

fun direct_table{b,i,l:nat | 0 < b + i + l}(
    p: OtContextPattern,
    back: int(b),
    input: int(i),
    look: int(l)
): Buf = let
    val output = bufn_make(4 * (back + input + look))
    val () = fields(back, output, 0, p.backAt)
    val () = fields(input, output, back, p.inputAt)
    val () = fields(look, output, back + input, p.lookAt)
    val () = bufn_set_len(output, 4 * (back + input + look))
in
    buf_index_close(output)
end

fun direct_look{b,i:nat}(p: OtContextPattern, back: int(b), input: int(i)): Buf = let
    val look = p.lookCount
in
    if back + input + look = 0 then
        buf_make(0)
    else
        direct_table(p, back, input, look)
end

fun direct_input{b:nat}(p: OtContextPattern, back: int(b)): Buf = let
    val input = p.inputCount
in
    direct_look(p, back, input)
end

fun direct(p: OtContextPattern): Buf = let
    val back = p.backCount
in
    direct_input(p, back)
end

fun first(): Buf = let
    val output = bufn_make(FIRST_OUTPUT_INITIAL_BYTES)
    val () = bufn_set32(output, 0, 2)
    val () = bufn_set_len(output, 4)
in
    buf_index_close(output)
end

implement ot_context_fields(info) =
    case+ info.encoding of
    | ContextGlyphs() => first()
    | ContextClasses() => first()
    | ContextCoverages() => direct(info.pattern)
