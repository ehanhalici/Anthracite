#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_text/unicode/unicode_property.sats"
staload "airlock.sats"
staload "data_text/unicode/property_writer.sats"

fun emit{c:nat}(output: &Buf >> _, first: int, last: int, value: int, count: int(c)): void = let
    val () = buf_index_var(output)
    val () = bufn_reserve(output, 12 * count + 28)
    val at = 4 + 3 * count
    val () = bufn_set32(output, at, first)
    val () = bufn_set32(output, at + 1, last)
    val () = bufn_set32(output, at + 2, value)
in
    buf_unindex_var(output)
end

fun compress{n,p,c,d:nat | p + n <= 1114112; 4 * 1114112 <= d} .<n>. (
    n: int(n),
    dense: !BufN(d),
    cp: int(p),
    start: int,
    previous: int,
    output: &Buf >> _,
    count: int(c)
): [r:nat] int(r) =
    if n = 0 then let
        val () = emit(output, start, cp - 1, previous, count)
    in
        count + 1
    end else let
        val value = bufn_get32(dense, cp)
    in
        if ieq(value, previous) then
            compress(n - 1, dense, cp + 1, start, previous, output, count)
        else let
            val () = emit(output, start, cp - 1, previous, count)
        in
            compress(n - 1, dense, cp + 1, cp, value, output, count + 1)
        end
    end

fun header{kind:int}(output: &Buf >> _, domain: PropertyDomain(kind), count: int): void = let
    val () = buf_index_var(output)
    val () = bufn_reserve(output, 16)
    val () = bufn_set32(output, 0, PROPERTY_MAGIC)
    val () = bufn_set32(output, 1, PROPERTY_VERSION)
    val () = bufn_set32(output, 2, property_domain_code(domain))
    val () = bufn_set32(output, 3, count)
in
    buf_unindex_var(output)
end

fun encode_rows{kind:int}{d:nat | 4 * 1114112 <= d}(
    domain: PropertyDomain(kind),
    dense: !BufN(d)
): Buf = let
    var output = buf_make(WORD16_MODULUS)
    val [c:int] count = compress(UNICODE_MAX_SCALAR, dense, 1, 0, bufn_get32(dense, 0), output, 0)
    val () = header(output, domain, count)
    val size = 16 + 12 * count
    val () = buf_extend(output, size)
in
    output
end

fun encode_dense{kind:int}{d:nat}(domain: PropertyDomain(kind), dense: !BufN(d)): Option_vt(Buf) =
    if bufn_capacity(dense) >= 4 * 1114112 then
        Some_vt(encode_rows(domain, dense))
    else
        None_vt()

implement property_encode(domain, dense) = let
    val () = buf_index_var(dense)
    val bytes = encode_dense(domain, dense)
    val () = buf_unindex_var(dense)
in
    bytes
end
