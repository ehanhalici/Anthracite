#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os_win/wide.sats"
staload "os_win/files_records.sats"

implement word_at(bytes, o) = let
    val high = byte_nat(bytes.[o + 3])
in
    if high > 127 then
        ~1
    else
        byte_nat(bytes.[o])
            + 256 * byte_nat(bytes.[o + 1])
            + 65536 * byte_nat(bytes.[o + 2])
            + 16777216 * high
end

implement record_next(bytes, t, h, o) = let
    val step = word_at(bytes, o)
in
    if step = 0 then
        0
    else if step < h then
        ~1
    else if step > t - h - o then
        ~1
    else
        o + step
end

implement record_name_bytes(bytes, t, h, w, o) = let
    val size = word_at(bytes, o + w)
in
    if size < 0 then
        ~1
    else if size > t - h - o then
        ~1
    else if size % 2 <> 0 then
        ~1
    else
        size
end

fun bytes_taken{n,m:nat | n <= SZ_MAX}{s,k:nat | s + k <= n; k <= m}{i:nat | i <= k} .<k-i>. (
    bytes: &(@[byte][n]),
    s: int(s),
    k: int(k),
    units: !BufN(m),
    i: int(i)
):<!wrt> void =
    if i < k then let
        val () = bufn_set(units, i, byte_nat(bytes.[s + i]))
    in
        bytes_taken(bytes, s, k, units, i + 1)
    end

(* A name with a 0 in it would end there as a C string: another one. *)
fn holds_zero(text: !Buf):<> bool = buf_find_byte(text, 0, buf_len(text), 0) >= 0

implement name_at(bytes, s, k) =
    if k < 2 then
        NameUntold()
    else let
        val units = bufn_make(k)
        val () = bytes_taken(bytes, s, k, units, 0)
        var text: Buf = buf_make(k)
        val exact = text_of_wide(units, k / 2, text)
        val () = bufn_free(units)
        val told = (if exact then not(holds_zero(text)) else false): bool
        val text = text
    in
        if told then let
            val () = buf_terminate(text)
        in
            NameRead(text)
        end else let
            val () = buf_free(text)
        in
            NameUntold()
        end
    end
