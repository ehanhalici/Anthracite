(* Callout and nested-quote appearance: the colour of a callout comes from its
   type name (the first three letters, lowercased), the indent of a nested
   container from how many quotes and callouts hold it. *)

fun lower_byte(b: int): int =
    if ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z) then
        iadd(b, 32)
    else
        b

fun k3(a: int, b: int, c: int): int = iadd(imul(a, 65536), iadd(imul(b, 256), c))

(* The byte at p of [p, e), lowercased; 0 outside it. *)
fun type_byte{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, e: int): int = (
    case+ doc_byte_in(d, p, e) of
    | @{found = true, at = b} => lower_byte(b)
    | @{found = false, at = _} => 0
)

(* The type name of the callout node i, as the key of its first three letters; 0 without one. *)
fun callout_key{nD1,tD1:nat}(d: !DocOf(nD1, tD1), callout: int): int = let
    val nn = doc_node_count(d)
in
    case+ node_ix(nn, callout) of
    | @{found = false, at = _} => 0
    | @{found = true, at = ci} => let
            val head = doc_find_child(d, ci, KCalloutHead)
        in
            case+ node_ix(nn, head) of
            | @{found = false, at = _} => 0
            | @{found = true, at = hi} => let
                    val info = doc_find_child(d, hi, KInfo)
                in
                    case+ node_ix(nn, info) of
                    | @{found = false, at = _} => 0
                    | @{found = true, at = ii} => let
                            val st = doc_node_start_at(d, ii)
                            val en = doc_node_end_at(d, ii)
                        in
                            k3(
                                type_byte(d, st, en),
                                type_byte(d, iadd(st, 1), en),
                                type_byte(d, iadd(st, 2), en)
                            )
                        end
                end
        end
end

(* Obsidian's palette, packed as red * 65536 + green * 256 + blue. *)
fun callout_rgb(key: int): int =
    if ieq(key, k3(CHAR_LOWER_N, CHAR_LOWER_O, CHAR_LOWER_T))
        orelse ieq(key, k3(CHAR_LOWER_I, CHAR_LOWER_N, CHAR_LOWER_F))
        orelse ieq(key, k3(CHAR_LOWER_T, CHAR_LOWER_O, CHAR_LOWER_D))
    then
        0x086DDD
    else if ieq(key, k3(CHAR_LOWER_A, CHAR_LOWER_B, CHAR_LOWER_S))
        orelse ieq(key, k3(CHAR_LOWER_S, CHAR_LOWER_U, CHAR_LOWER_M))
        orelse ieq(key, k3(CHAR_LOWER_T, CHAR_LOWER_L, CHAR_LOWER_D))
        orelse ieq(key, k3(CHAR_LOWER_T, CHAR_LOWER_I, CHAR_LOWER_P))
        orelse ieq(key, k3(CHAR_LOWER_H, CHAR_LOWER_I, CHAR_LOWER_N))
        orelse ieq(key, k3(CHAR_LOWER_I, CHAR_LOWER_M, CHAR_LOWER_P))
    then
        0x00BFBC
    else if ieq(key, k3(CHAR_LOWER_S, CHAR_LOWER_U, CHAR_LOWER_C))
        orelse ieq(key, k3(CHAR_LOWER_C, CHAR_LOWER_H, CHAR_LOWER_E))
        orelse ieq(key, k3(CHAR_LOWER_D, CHAR_LOWER_O, CHAR_LOWER_N))
    then
        0x08B94E
    else if ieq(key, k3(CHAR_LOWER_Q, CHAR_LOWER_U, CHAR_LOWER_E))
        orelse ieq(key, k3(CHAR_LOWER_H, CHAR_LOWER_E, CHAR_LOWER_L))
        orelse ieq(key, k3(CHAR_LOWER_F, CHAR_LOWER_A, CHAR_LOWER_Q))
    then
        0xE0A300
    else if ieq(key, k3(CHAR_LOWER_W, CHAR_LOWER_A, CHAR_LOWER_R))
        orelse ieq(key, k3(CHAR_LOWER_C, CHAR_LOWER_A, CHAR_LOWER_U))
        orelse ieq(key, k3(CHAR_LOWER_A, CHAR_LOWER_T, CHAR_LOWER_T))
    then
        0xEC7500
    else if ieq(key, k3(CHAR_LOWER_F, CHAR_LOWER_A, CHAR_LOWER_I))
        orelse ieq(key, k3(CHAR_LOWER_M, CHAR_LOWER_I, CHAR_LOWER_S))
        orelse ieq(key, k3(CHAR_LOWER_D, CHAR_LOWER_A, CHAR_LOWER_N))
        orelse ieq(key, k3(CHAR_LOWER_E, CHAR_LOWER_R, CHAR_LOWER_R))
        orelse ieq(key, k3(CHAR_LOWER_B, CHAR_LOWER_U, CHAR_LOWER_G))
    then
        0xE93147
    else if ieq(key, k3(CHAR_LOWER_E, CHAR_LOWER_X, CHAR_LOWER_A)) then
        0x7852EE
    else if ieq(key, k3(CHAR_LOWER_Q, CHAR_LOWER_U, CHAR_LOWER_O))
        orelse ieq(key, k3(CHAR_LOWER_C, CHAR_LOWER_I, CHAR_LOWER_T))
    then
        0x9E9E9E
    else
        0x086DDD

fun rgb_alpha(rgb: int, a: int): uint =
    col_rgba(idiv(rgb, 65536), imod(idiv(rgb, 256), 256), imod(rgb, 256), a)

fun callout_color{nD1,tD1:nat}(d: !DocOf(nD1, tD1), callout: int): uint =
    rgb_alpha(callout_rgb(callout_key(d, callout)), 255)

fun callout_tint{nD1,tD1:nat}(d: !DocOf(nD1, tD1), callout: int): uint =
    rgb_alpha(callout_rgb(callout_key(d, callout)), 28)

(* How many quotes and callouts hold node i (links climbed with a fuel of the node count). *)
fun container_depth_at{nD1,tD1:nat}{k:nat} .<k>. (
    fuel: int(k),
    d: !DocOf(nD1, tD1),
    nn: int(nD1),
    i: int,
    acc: int
): int =
    if fuel = 0 then
        acc
    else (
        case+ node_ix(nn, i) of
        | @{found = false, at = _} => acc
        | @{found = true, at = ci} => let
                val k = doc_node_kind_at(d, ci)
                val up = (
                    if is_kind(k, KQuote) orelse is_kind(k, KCallout) then
                        iadd(acc, 1)
                    else
                        acc
                ): int
            in
                container_depth_at(fuel - 1, d, nn, doc_node_parent_at(d, ci), up)
            end
    )

fun container_depth{nD1,tD1:nat}{ix:nat | ix < nD1}(d: !DocOf(nD1, tD1), i: int(ix)): int = let
    val nn = doc_node_count(d)
in
    container_depth_at(nn, d, nn, doc_node_parent_at(d, i), 0)
end

(* The colour of a callout title leaf (the type shown as the title, or the title
   text); found=false for any other leaf. *)
fun title_color{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind
): @{found = bool, color = uint} =
    if is_kind(k, KInfo) orelse is_kind(k, KText) then (
        if is_kind(parent_kind(d, i), KCalloutHead) then let
            val head = doc_node_parent_at(d, i)
            val nn = doc_node_count(d)
        in
            case+ node_ix(nn, head) of
            | @{found = false, at = _} => @{found = false, color = 0u}
            | @{found = true, at = hi} => @{
                    found = true,
                    color = callout_color(d, doc_node_parent_at(d, hi))
                }
        end else
            @{found = false, color = 0u}
    ) else
        @{found = false, color = 0u}
