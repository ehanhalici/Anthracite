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
#include "foundation/arith_strict.hats"

(* Word slot s .. s+n-1 of a table of c bytes: 4*(s+n) <= c is the proof; the offsets stored are at,
   at+2, ..., and the last one plus two is still an int (the pattern keeps them inside its span). *)
fun fields{c,n,s,a:nat | 4 * (s + n) <= c; c <= SZ_MAX; a + 2 * n <= SZ_MAX + 2} .<n>. (
    n: int(n),
    output: !BufN(c),
    slot: int(s),
    at: int(a)
):<!wrt> void =
    if n = 0 then
        ()
    else let
        val () = bufn_set32(output, slot, at)
    in
        fields(n - 1, output, slot + 1, at + 2)
    end

(* The three runs of a pattern, each as its position and its count (the facts of the pattern's type). *)
fun direct_table
    {ba,b,ia,i,la,l:nat |
        0 < b + i + l;
        b <= 65535;
        i <= 65535;
        l <= 65535;
        ba + 2 * b <= SZ_MAX + 2;
        ia + 2 * i <= SZ_MAX + 2;
        la + 2 * l <= SZ_MAX + 2
    }
(
    backAt: int(ba),
    back: int(b),
    inputAt: int(ia),
    input: int(i),
    lookAt: int(la),
    look: int(l)
):<1> Buf = let
    val output = bufn_make(4 * (back + input + look))
    val () = fields(back, output, 0, backAt)
    val () = fields(input, output, back, inputAt)
    val () = fields(look, output, back + input, lookAt)
    val () = bufn_set_len(output, 4 * (back + input + look))
in
    buf_index_close(output)
end

fn direct{m:nat}(p: OtContextPatternOf(m)):<1> Buf = let
    val backAt = p.backAt
    and back = p.backCount
    and inputAt = p.inputAt
    and input = p.inputCount
    and lookAt = p.lookAt
    and look = p.lookCount
in
    if back + input + look = 0 then
        buf_make(0)
    else
        direct_table(backAt, back, inputAt, input, lookAt, look)
end

fn first():<1> Buf = let
    val output = bufn_make(FIRST_OUTPUT_INITIAL_BYTES)
    val () = bufn_set32(output, 0, 2)
    val () = bufn_set_len(output, 4)
in
    buf_index_close(output)
end

implement ot_context_fields{m}(info) =
    case+ info.encoding of
    | ContextGlyphs() => first()
    | ContextClasses() => first()
    | ContextCoverages() => direct{m}(info.pattern)
