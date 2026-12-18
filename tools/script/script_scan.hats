#include "text_scan.hats"

typedef SourcePart(e:int) = [q:nat | q <= e] @{
    last = int,
    next = int(q),
    valid = bool
}

typedef SourceRow(e:int) = [f:nat | f <= e] @{
    first = int,
    last = int,
    field = int(f),
    valid = bool
}

(* The optional ".." tail of a range: a second hex scalar. *)
fun source_tail{n,e,p:nat | p <= e; e <= n}(
    b: !BufN(n),
    e: int(e),
    p: int(p),
    first: int
): SourcePart(e) =
    if not(ieq(scan_byte(b, e, p), 46)) then
        @{last = first, next = p, valid = true}
    else if p + 2 <= e then let
        val @(last, q) = scan_hex(b, e, p + 2, 0)
        val grown = (if q > p + 2 then true else false)
    in
        @{
            last = last,
            next = q,
            valid = (
                if grown then
                    ieq(scan_byte(b, e, p + 1), 46)
                else
                    false
            )
        }
    end else
        @{last = first, next = p, valid = false}

fun source_range_after{n,e,s:nat | s <= e; e <= n}(
    b: !BufN(n),
    e: int(e),
    sep: int(s),
    first: int,
    last: int,
    ok: bool
): SourceRow(e) =
    if sep < e then let
        val field = scan_blank(b, e, sep + 1)
        val valid =
            ok
                andalso ieq(scan_byte(b, e, sep), 59)
                andalso ige(first, 0)
                andalso ige(last, first)
                andalso ilt(last, 1114112)
    in
        @{first = first, last = last, field = field, valid = valid}
    end else
        @{first = first, last = last, field = e, valid = false}

(* "first[..last] ; field" at p inside the line [p, e). *)
fun source_range{n,e,p:nat | p <= e; e <= n}(b: !BufN(n), e: int(e), p: int(p)): SourceRow(e) = let
    val @(first, q) = scan_hex(b, e, p, 0)
    val part = source_tail(b, e, q, first)
    val sep = scan_blank(b, e, part.next)
    val grown = (if q > p then true else false)
in
    source_range_after(b, e, sep, first, part.last, (if grown then part.valid else false))
end

fun lower_letter(c: int): bool = ige(c, 97) andalso ile(c, 122)

fun tag_bytes{n,p:nat | p + 4 <= n}(b: !BufN(n), p: int(p)): bool =
    ige(bufn_get(b, p), 65)
        andalso ile(bufn_get(b, p), 90)
        andalso lower_letter(bufn_get(b, p + 1))
        andalso lower_letter(bufn_get(b, p + 2))
        andalso lower_letter(bufn_get(b, p + 3))

fun tag_code{n,p:nat | p + 4 <= n}(b: !BufN(n), p: int(p)): int = let
    val code =
        ((bufn_get(b, p) * 16777216)
            + ((bufn_get(b, p + 1) * WORD16_MODULUS)
                + ((bufn_get(b, p + 2) * 256) + bufn_get(b, p + 3))))
in
    if script_code_valid(airlock_int(code)) then
        code
    else
        ~1
end

(* A four-letter script tag at p inside the text [0, e), or ~1. *)
fun source_tag{n,e,p:nat | p <= e; e <= n}(b: !BufN(n), e: int(e), p: int(p)): int =
    if p + 4 <= e then
        (if tag_bytes(b, p) then tag_code(b, p) else ~1)
    else
        ~1

(* The k bytes at p of src copied to the start of dst; a range outside either capacity copies
   nothing. *)
fun copy_indexed{n,m:nat}{p,k:int}(dst: !BufN(n), src: !BufN(m), p: int(p), k: int(k)): void =
    if p >= 0 then (
        if k >= 0 then (
            if p + k <= bufn_capacity(src) then (
                if k <= bufn_capacity(dst) then
                    bufn_copy(dst, 0, src, p, k)
                else
                    ()
            ) else
                ()
        ) else
            ()
    ) else
        ()

fun copy_slice{p,k:int}(dst: &Buf >> Buf, src: !Buf, p: int(p), k: int(k)): void = let
    val () = buf_index_var(dst)
    val () = buf_index_borrow(src)
    val () = copy_indexed(dst, src, p, k)
    val () = buf_unindex_borrow(src)
in
    buf_unindex_var(dst)
end

(* A borrowed Buf is read through an owned copy of the bytes [p, en): one copy
   per call, then the scanners above see a capacity they can prove against. *)
fun slice_copy(b: !Buf, p: int, en: int): Buf = let
    val len = airlock_int(en - p)
in
    if len >= 0 then let
        var s: Buf = buf_make(airlock_int(len + 1))
        val () = copy_slice(s, b, airlock_int(p), len)
        val () = buf_extend(s, len)
    in
        s
    end else let
        val () = println!("event=script_scan status=rejected reason=negative_slice")
    in
        anth_die_box()
    end
end
