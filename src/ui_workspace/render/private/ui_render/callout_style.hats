(* Callout and nested-quote appearance: the colour of a callout comes from its
   type name (the first three letters, lowercased), the indent of a nested
   container from how many quotes and callouts hold it. *)

fn lower_byte{b:nat | b < 256}(b: int(b)):<> [r:nat | r < 256] int(r) =
    if b < CHAR_UPPER_A then
        b
    else if b <= CHAR_UPPER_Z then
        b + 32
    else
        b

(* Three bytes packed as a * 65536 + b * 256 + c (below 2^24). *)
fn k3{a,b,c:nat | a < 256; b < 256; c < 256}(a: int(a), b: int(b), c: int(c)):<> int =
    a * 65536 + (b * 256 + c)

(* The byte at p of [p, e), lowercased; 0 outside it. *)
fn type_byte{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, e: int):<1> [r:nat | r < 256] int(r) = (
    case+ doc_byte_in(d, p, e) of
    | @{found = true, at = b} => lower_byte(b)
    | @{found = false, at = _} => 0
)

(* The type name of the callout node i, as the key of its first three letters; 0 without one. *)
fn callout_key{nD1,tD1:nat}(d: !DocOf(nD1, tD1), callout: int):<1> int = let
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
                            val en = doc_node_end_at(d, ii)
                        in
                            (* a start outside the text has no type name *)
                            case+ text_ix(doc_text_len(d), doc_node_start_at(d, ii)) of
                            | @{found = false, at = _} => 0
                            | @{found = true, at = st} => let
                                    prval () = doc_bounds(d)
                                in
                                    k3(
                                        type_byte(d, st, en),
                                        type_byte(d, st + 1, en),
                                        type_byte(d, st + 2, en)
                                    )
                                end
                        end
                end
        end
end

(* Obsidian's palette, packed as red * 65536 + green * 256 + blue. *)
fn callout_rgb(key: int):<1> [v:nat | v < 16777216] int(v) =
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

fn rgb_alpha{v:nat}(rgb: int(v), a: int):<1> uint =
    col_rgba(rgb / 65536, (rgb / 256) % 256, rgb % 256, a)

fn callout_color{nD1,tD1:nat}(d: !DocOf(nD1, tD1), callout: int):<1> uint =
    rgb_alpha(callout_rgb(callout_key(d, callout)), 255)

fn callout_tint{nD1,tD1:nat}(d: !DocOf(nD1, tD1), callout: int):<1> uint =
    rgb_alpha(callout_rgb(callout_key(d, callout)), 28)

(* How many quotes and callouts hold node i: node c and its ancestors are counted into acc. A
   parent precedes its child in the node table (doc_node_add rejects a later parent), so the
   index falls each step and acc stays below the nodes left. *)
fun container_depth_at{nD1,tD1:nat}{c,a:nat | a + c < nD1} .<c>. (
    d: !DocOf(nD1, tD1),
    c: int(c),
    acc: int(a)
):<1> [r:nat | r <= nD1] int(r) = let
    prval () = doc_bounds(d)
    val k = doc_node_kind_at(d, c)
    val up = (
        if is_kind(k, KQuote) orelse is_kind(k, KCallout) then
            acc + 1
        else
            acc
    ): [u:nat | u <= a + 1] int(u)
    val p = doc_node_parent_at(d, c)
in
    if p < 0 then
        up
    else if p < c then
        container_depth_at(d, p, up)
    else
        up
end

fn container_depth{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix)
):<1> [r:nat | r <= nD1] int(r) = let
    val p = doc_node_parent_at(d, i)
in
    if p < 0 then
        0
    else if p < i then
        container_depth_at(d, p, 0)
    else
        0
end

implement container_indent(d, i, step) = let
    prval () = doc_bounds(d)
in
    px_cut(docpx_rows(container_depth(d, i), step))
end

(* The colour of a callout title leaf (the type shown as the title, or the title text); found
   is false for any other leaf. *)
typedef TitleColor = [b:bool] @{
    found = bool(b),
    color = uint
}

fn title_color{nD1,tD1:nat}{ix:nat | ix < nD1}(
    d: !DocOf(nD1, tD1),
    i: int(ix),
    k: NodeKind
):<1> TitleColor =
    if not(is_kind(k, KInfo) orelse is_kind(k, KText)) then
        @{found = false, color = 0u}
    else if is_kind(parent_kind(d, i), KCalloutHead) then let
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
