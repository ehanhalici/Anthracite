#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/common/ui_font_pick.sats"

fun font_byte_lower{v:nat | v < 256}(b: int(v)): int =
    if ige(b, 65) andalso ile(b, 90) then
        b + 32
    else
        b

(* b[off, off + 7) is "regular" up to ASCII case; the caller proved off + 7 <= n. *)
fun regular_at{n:nat | n <= SZ_MAX}{o:nat | o + 7 <= n}(b: !BufN(n), off: int(o)): bool =
    ieq(font_byte_lower(bufn_get(b, off)), 114)
        andalso ieq(font_byte_lower(bufn_get(b, off + 1)), 101)
        andalso ieq(font_byte_lower(bufn_get(b, off + 2)), 103)
        andalso ieq(font_byte_lower(bufn_get(b, off + 3)), 117)
        andalso ieq(font_byte_lower(bufn_get(b, off + 4)), 108)
        andalso ieq(font_byte_lower(bufn_get(b, off + 5)), 97)
        andalso ieq(font_byte_lower(bufn_get(b, off + 6)), 114)

(* The name occupies [o, o + l) inside the capacity, so every window is proven. *)
fun regular_scan{n,o,l:nat | o + l <= n; n <= SZ_MAX}{p:nat | p <= l} .<l-p>. (
    b: !BufN(n),
    o: int(o),
    l: int(l),
    p: int(p)
): bool =
    if p + 7 > l then
        false
    else if regular_at(b, o + p) then
        true
    else
        regular_scan(b, o, l, p + 1)

(* The bytes of the name past the capacity are zero, which no letter of "regular" is: the window
   is read up to the capacity. *)
fun regular_name{n:nat | n <= SZ_MAX}(b: !BufN(n), off: I32, len: I32): bool =
    if off < 0 then let
        val () = println!("event=font_name_scan status=rejected reason=negative_name_offset")
    in
        false
    end else if len < 0 then let
        val () = println!("event=font_name_scan status=rejected reason=negative_name_length")
    in
        false
    end else let
        val cap = bufn_capacity(b)
    in
        if off <= cap then (
            if len <= cap - off then
                regular_scan(b, off, len, 0)
            else
                regular_scan(b, off, cap - off, 0)
        ) else
            false
    end

fun fname_has_regular(names: &Buf >> _, off: I32, len: I32): bool = let
    val () = buf_index_var(names)
    val r = regular_name(names, off, len)
    val () = buf_unindex_var(names)
in
    r
end

(* The first row of the catalogue (k rows, n of them not looked at yet) whose name holds "regular";
   0 when none does. *)
fun regular_row{k,n:nat | n <= k} .<n>. (
    k: int(k),
    rem: int(n),
    fnames: &Buf >> _,
    fmeta: &Buf >> _
): int =
    if rem = 0 then
        0
    else let
        val i = k - rem
        val q = meta_words(fmeta, i)
    in
        if q.found then (
            if ige(q.w3, 7) andalso fname_has_regular(fnames, q.w2, q.w3) then
                i
            else
                regular_row(k, rem - 1, fnames, fmeta)
        ) else
            0
    end

fun path_is(fpaths: !Buf, off: I32, len: I32, preferred: string): bool =
    ieq(len, c_strlen(preferred)) andalso buf_has_str_at(fpaths, off, preferred, false)

(* The row whose path is preferred, or ~1 when the catalogue does not hold it. *)
fun preferred_row{k,n:nat | n <= k} .<n>. (
    k: int(k),
    rem: int(n),
    fpaths: !Buf,
    fmeta: &Buf >> _,
    preferred: string
): [r:int | r >= ~1; r < k] int(r) =
    if rem = 0 then
        ~1
    else let
        val i = k - rem
        val q = meta_words(fmeta, i)
    in
        if q.found then (
            if path_is(fpaths, q.w0, q.w1, preferred) then
                i
            else
                preferred_row(k, rem - 1, fpaths, fmeta, preferred)
        ) else
            ~1
    end

fun picked{k:nat}(
    k: int(k),
    fnames: &Buf >> _,
    fpaths: !Buf,
    fmeta: &Buf >> _,
    preferred: string
): int = let
    val row =
        if igt(c_strlen(preferred), 0) then
            preferred_row(k, k, fpaths, fmeta, preferred)
        else
            ~1
in
    if ige(row, 0) then
        row
    else
        regular_row(k, k, fnames, fmeta)
end

fun picked_row(
    fnames: &Buf >> _,
    fpaths: !Buf,
    fmeta: &Buf >> _,
    fcnt: int,
    preferred: string
): int = let
    val [k:int] k = airlock_int(fcnt)
in
    if k > 0 then
        picked(k, fnames, fpaths, fmeta, preferred)
    else
        0
end

implement ui_font_fill_default(fpath, fnames, fpaths, fmeta, fcnt, preferred) =
    if ieq(buf_len(fpath), 0) andalso igt(fcnt, 0) then let
        val sel = picked_row(fnames, fpaths, fmeta, fcnt, preferred)
        val q = meta_words(fmeta, sel)
    in
        if q.found then
            buffer_append_sized(fpath, fpaths, q.w0, q.w1)
        else
            ()
    end else
        ()
