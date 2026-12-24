(* The shelf of cpu_textures.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx_cpu/cpu_ink.sats"
staload _ = "gfx_cpu/cpu_ink.dats"
staload "gfx_cpu/cpu_rows.sats"
staload _ = "gfx_cpu/cpu_rows.dats"
staload "gfx_cpu/cpu_textures.sats"

fun free_from{k:nat} .<k>. (shelf: ShelfOf(k)):<1> void =
    case+ shelf of
    | ~SHELF_END() => ()
    | ~SHELF_COVER(_ | _, _, _, _, n, texels, rest) => let
            val () = mem_array_free<byte>(texels, i2sz(n))
        in
            free_from(rest)
        end
    | ~SHELF_PICTURE(_ | _, _, _, _, n, texels, rest) => let
            val () = mem_array_free<Pixel>(texels, i2sz(n))
        in
            free_from(rest)
        end

implement shelf_free(shelf) = free_from(shelf)

(* The texture of the name alone, taken out of the shelf where it stands: its own box, so nothing is
   allocated. The end when there is none. *)
fun take{k:nat} .<k>. (
    shelf: &ShelfOf(k) >> ShelfOf(k - t),
    name: TexName
):<!wrt> #[t:nat | t <= 1; t <= k] ShelfOf(t) =
    case+ shelf of
    | SHELF_END() => SHELF_END()
    | @SHELF_COVER(pf | it, _, _, _, _, _, rest) =>
        if it = name then let
            val after = rest
            val () = rest := SHELF_END()
            prval () = fold@(shelf)
            val taken = shelf
            val () = shelf := after
        in
            taken
        end else let
            val taken = take(rest, name)
            prval () = fold@(shelf)
        in
            taken
        end
    | @SHELF_PICTURE(pf | it, _, _, _, _, _, rest) =>
        if it = name then let
            val after = rest
            val () = rest := SHELF_END()
            prval () = fold@(shelf)
            val taken = shelf
            val () = shelf := after
        in
            taken
        end else let
            val taken = take(rest, name)
            prval () = fold@(shelf)
        in
            taken
        end

(* The one texture in front of the others. *)
fn put{k:nat}(shelf: &ShelfOf(k) >> ShelfOf(k + 1), one: ShelfOf(1)):<!wrt> void =
    case+ one of
    | @SHELF_COVER(pf | _, _, _, _, _, _, rest) => let
            val+ ~SHELF_END() = rest
            val () = rest := shelf
            prval () = fold@(one)
        in
            shelf := one
        end
    | @SHELF_PICTURE(pf | _, _, _, _, _, _, rest) => let
            val+ ~SHELF_END() = rest
            val () = rest := shelf
            prval () = fold@(one)
        in
            shelf := one
        end

fn is_front(shelf: !Shelf, name: TexName):<> bool =
    case+ shelf of
    | SHELF_END() => false
    | SHELF_COVER(_ | it, _, _, _, _, _, _) => it = name
    | SHELF_PICTURE(_ | it, _, _, _, _, _, _) => it = name

fn bring(shelf: &Shelf >> _, name: TexName):<!wrt> bool = let
    val one = take(shelf, name)
in
    case+ one of
    | ~SHELF_END() => false
    | SHELF_COVER(_ | _, _, _, _, _, _, _) => let
            val () = put(shelf, one)
        in
            true
        end
    | SHELF_PICTURE(_ | _, _, _, _, _, _, _) => let
            val () = put(shelf, one)
        in
            true
        end
end

implement shelf_raise(shelf, name) =
    if is_front(shelf, name) then
        true
    else
        bring(shelf, name)

implement shelf_drop(shelf, name) = free_from(take(shelf, name))

implement shelf_front(shelf) =
    case+ shelf of
    | SHELF_END() => @{kind = TexelNone(), w = 1, h = 1, stamp = 0ull}
    | SHELF_COVER(_ | _, stamp, w, h, _, _, _) => @{
            kind = TexelCover(),
            w = w,
            h = h,
            stamp = stamp
        }
    | SHELF_PICTURE(_ | _, stamp, w, h, _, _, _) => @{
            kind = TexelPicture(),
            w = w,
            h = h,
            stamp = stamp
        }

(* ---- What a texture is made of ---- *)

(* w * h as a size, or ~1 when it is none. *)
fn area_of{w,h:pos | w <= PX_MAX; h <= PX_MAX}(
    w: int(w),
    h: int(h)
):<> [n:int | n >= ~1; n <= SZ_MAX] (option_p(MUL(h, w, n), n >= 0) | int(n)) = let
    prval pf = mul_make{h,w}()
    prval () = arith_mul_nat_bound{PX_MAX,PX_MAX}(pf)
    prval () = mul_elim(pf)
    val n = llint_mul{h,w}(g1int2int_int_llint(h), g1int2int_int_llint(w))
in
    if n <= 1073741823LL then
        (Some_p(pf) | int_of_llint(n))
    else
        (None_p() | ~1)
end

implement shelf_add_cover(shelf, name, w, h) = let
    val (some | n) = area_of(w, h)
in
    if n < 0 then
        false
    else let
        prval Some_p(pf) = some
        val texels = mem_array_make_elt<byte>(i2sz(n), byte_of_int(0))
        val one = SHELF_COVER(pf | name, name, w, h, n, texels, SHELF_END())
        val () = put(shelf, one)
    in
        true
    end
end

fun texels_from{l:addr}{a,n:nat | 4 * a <= n; a <= PIXELS_MAX}{i:nat | i <= a} .<a-i>. (
    texels: !arrayptr(Pixel, l, a),
    a: int(a),
    pixels: !BufN(n),
    i: int(i)
):<!wrt> void =
    if i < a then let
        val word = g0int2uint_int_uint(bufn_get32(pixels, i))
        val () = arrayptr_set_at(texels, i, pixel_of_rgba(word))
    in
        texels_from(texels, a, pixels, i + 1)
    end else
        ()

implement shelf_add_picture{n,w,h,a}(pf | shelf, name, w, h, pixels) = let
    val room = bufn_capacity(pixels)
    prval () = mul_nat_nat_nat(pf)
    prval () = arith_mul_nat_bound{PX_MAX,PX_MAX}(pf)
    prval () = mul_elim(pf)
    val a = arith_mul{h,w}(h, w)
    val texels = mem_array_make_elt<Pixel>(i2sz(a), 0u)
    val () = texels_from(texels, a, pixels, 0)
    val one = SHELF_PICTURE(pf | name, name, w, h, a, texels, SHELF_END())
in
    put(shelf, one)
end

(* ---- Writing coverage ---- *)

fun bytes_from
    {l:addr}
    {b,s,k,c,n:nat | b + k <= c; s + k <= n; c <= SZ_MAX; n <= SZ_MAX}
    {i:nat | i <= k}
    .<k-i>.
(
    texels: !arrayptr(byte, l, c),
    b: int(b),
    pixels: !BufN(n),
    s: int(s),
    k: int(k),
    i: int(i)
):<!wrt> void =
    if i < k then let
        val () = arrayptr_set_at(texels, b + i, byte_of_int(bufn_get(pixels, s + i)))
    in
        bytes_from(texels, b, pixels, s, k, i + 1)
    end else
        ()

(* The rows y .. of the texture from the rows of the source: r of them are left, the first at s. *)
fun rows_from
    {l:addr}
    {tw,th,c:nat | tw <= PX_MAX; th <= PX_MAX; c <= SZ_MAX}
    {n,s,left,row,k,x:nat | n <= SZ_MAX; x + k <= tw; s + left + k <= n; 0 < row; row <= PX_MAX}
    {r:pos | r <= PX_MAX}
    {y:nat | y <= th + PX_MAX}
    .<r>.
(
    pf: MUL(th, tw, c), left: MUL(r - 1, row, left) | texels: !arrayptr(byte, l, c),
    tw: int(tw),
    th: int(th),
    x: int(x),
    y: int(y),
    pixels: !BufN(n),
    s: int(s),
    row: int(row),
    k: int(k),
    r: int(r)
):<!wrt> void =
    if y < th then let
        val () = bytes_from(texels, row_start(pf | y, tw) + x, pixels, s, k, 0)
    in
        if r > 1 then let
            prval next = mul_add_const{~1}(left)
            prval () = mul_nat_nat_nat(next)
        in
            rows_from(pf, next | texels, tw, th, x, y + 1, pixels, s + row, row, k, r - 1)
        end else
            ()
    end else
        ()

fn front_write
    {n,o,w,h,row,skipped:nat |
        n <= SZ_MAX;
        0 < w;
        0 < h;
        h <= PX_MAX;
        0 < row;
        row <= PX_MAX;
        o + skipped + w <= n
    }
(
    left: MUL(h - 1, row, skipped) | shelf: !Shelf,
    stamp: TexStamp,
    x: PxNat,
    y: PxNat,
    w: int(w),
    h: int(h),
    pixels: !BufN(n),
    row: int(row),
    off: int(o)
):<!wrt> void =
    case+ shelf of
    | SHELF_END() => ()
    | SHELF_PICTURE(_ | _, _, _, _, _, _, _) => ()
    | @SHELF_COVER(pf | _, it, tw, th, _, texels, _) => let
            val () = it := stamp
            val () =
                if x < tw then
                    rows_from(pf, left | texels, tw, th, x, y, pixels, off, row, min(w, tw - x), h)
                else
                    ()
        in
            fold@(shelf)
        end

implement shelf_write_cover(left | shelf, name, stamp, x, y, w, h, pixels, row, off) = let
    val room = bufn_capacity(pixels)
    prval () = mul_nat_nat_nat(left)
in
    if shelf_raise(shelf, name) then
        front_write(left | shelf, stamp, x, y, w, h, pixels, row, off)
    else
        ()
end
