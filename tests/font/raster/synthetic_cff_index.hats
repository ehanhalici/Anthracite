(* The INDEXes of a synthetic CFF face over the items the including file describes: CffItems and
   item_bytes(kind, n, k, b), which writes item k of a series of the given kind and size. *)
fun item_length(kind: CffItems, n: int, k: int): int = let
    var t: Buf = buf_make(16)
    val () = item_bytes(kind, n, k, t)
    val len = buf_len(t)
    val () = buf_free(t)
in
    len
end

fun index_offsets{r:nat} .<r>. (
    left: int(r),
    kind: CffItems,
    n: int,
    k: int,
    off: int,
    b: &Buf >> _
): void =
    if left = 0 then
        ()
    else let
        val () = put32(b, off)
    in
        if left = 1 then
            ()
        else
            index_offsets(left - 1, kind, n, k + 1, off + item_length(kind, n, k), b)
    end

fun index_items{r:nat} .<r>. (left: int(r), kind: CffItems, n: int, k: int, b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = item_bytes(kind, n, k, b)
    in
        index_items(left - 1, kind, n, k + 1, b)
    end

(* An INDEX of count items with four-byte offsets. *)
fun index_buf{c:nat}(kind: CffItems, count: int(c), n: int): Buf = let
    var b: Buf = buf_make(64)
    val () = put16(b, count)
    val () =
        if count = 0 then
            ()
        else let
            val () = put8(b, 4)
            val () = index_offsets(count + 1, kind, n, 0, 1, b)
        in
            index_items(count, kind, n, 0, b)
        end
in
    b
end

fun cff_head_and_name(b: &Buf >> _): void = let
    val () = put8(b, 1)
    val () = put8(b, 0)
    val () = put8(b, 4)
    val () = put8(b, 4)
    val () = put16(b, 1)
    val () = put8(b, 1)
    val () = put8(b, 1)
    val () = put8(b, 2)
in
    put8(b, 65)
end

fun top_index_head(b: &Buf >> _, dict_bytes: int): void = let
    val () = put16(b, 1)
    val () = put8(b, 1)
    val () = put8(b, 1)
in
    put8(b, 1 + dict_bytes)
end
