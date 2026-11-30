#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/common/ui_font_pick.sats"

fun font_byte_lower(b: int): int =
    if ige(b, 65) andalso ile(b, 90) then
        iadd(b, 32)
    else
        b

(* b[off, off + 7) is "regular" up to ASCII case; the caller proved off + 7 <= n. *)
fun regular_at{n:nat}{o:nat | o + 7 <= n}(b: !BufN(n), off: int(o)): bool =
    ieq(font_byte_lower(bufn_get(b, off)), 114)
        andalso ieq(font_byte_lower(bufn_get(b, off + 1)), 101)
        andalso ieq(font_byte_lower(bufn_get(b, off + 2)), 103)
        andalso ieq(font_byte_lower(bufn_get(b, off + 3)), 117)
        andalso ieq(font_byte_lower(bufn_get(b, off + 4)), 108)
        andalso ieq(font_byte_lower(bufn_get(b, off + 5)), 97)
        andalso ieq(font_byte_lower(bufn_get(b, off + 6)), 114)

(* The name occupies [o, o + l) inside the capacity, so every window is proven. *)
fun regular_scan{n,o,l:nat | o + l <= n}{p:nat | p <= l} .<l-p>. (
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

fun regular_name{n:nat}(b: &BufN(n) >> BufN(n2), off: int, len: int): #[n2:nat] bool = let
    val [o:int] o = airlock_int(off)
    val [l:int] l = airlock_int(len)
in
    if o < 0 then let
        val () = println!("event=font_name_scan status=rejected reason=negative_name_offset")
    in
        false
    end else if l < 0 then let
        val () = println!("event=font_name_scan status=rejected reason=negative_name_length")
    in
        false
    end else let
        val () = bufn_reserve(b, o + l)
    in
        regular_scan(b, o, l, 0)
    end
end

fun fname_has_regular(names: &Buf >> _, off: int, len: int): bool = let
    val () = buf_index_var(names)
    val r = regular_name(names, off, len)
    val () = buf_unindex_var(names)
in
    r
end

fun regular_row{n:nat} .<n>. (rem: int(n), fnames: &Buf >> _, fmeta: &Buf >> _, i: int): int =
    if rem = 0 then
        0
    else (
        case+ path_meta_row(fmeta, i) of
        | ~Some_vt(row) => let
                val ok =
                    ige(row.name_len, 7)
                        andalso fname_has_regular(fnames, row.name_off, row.name_len)
            in
                if ok then
                    i
                else
                    regular_row(rem - 1, fnames, fmeta, iadd(i, 1))
            end
        | ~None_vt() => 0
    )

fun path_is(fpaths: !Buf, row: PathRow, preferred: string): bool =
    ieq(row.path_len, c_strlen(preferred))
        andalso buf_has_str_at(fpaths, row.path_off, preferred, false)

(* The row whose path is preferred, or ~1 when the catalogue does not hold it. *)
fun preferred_row{n:nat} .<n>. (
    rem: int(n),
    fpaths: !Buf,
    fmeta: &Buf >> _,
    preferred: string,
    i: int
): int =
    if rem = 0 then
        ~1
    else (
        case+ path_meta_row(fmeta, i) of
        | ~Some_vt(row) =>
            if path_is(fpaths, row, preferred) then
                i
            else
                preferred_row(rem - 1, fpaths, fmeta, preferred, iadd(i, 1))
        | ~None_vt() => ~1
    )

fun picked{n:nat}(
    rem: int(n),
    fnames: &Buf >> _,
    fpaths: !Buf,
    fmeta: &Buf >> _,
    preferred: string
): int = let
    val row =
        if igt(c_strlen(preferred), 0) then
            preferred_row(rem, fpaths, fmeta, preferred, 0)
        else
            ~1
in
    if ige(row, 0) then
        row
    else
        regular_row(rem, fnames, fmeta, 0)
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
    in
        case+ path_meta_row(fmeta, sel) of
        | ~Some_vt(row) =>
            buffer_append_range(fpath, fpaths, row.path_off, iadd(row.path_off, row.path_len))
        | ~None_vt() => ()
    end else
        ()
