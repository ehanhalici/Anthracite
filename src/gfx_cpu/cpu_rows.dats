(* The loops of cpu_rows.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "gfx_cpu/cpu_ink.sats"
staload _ = "gfx_cpu/cpu_ink.dats"
staload "gfx_cpu/cpu_rows.sats"

(* (y + 1) * w is at most h * w. *)
implement{} row_start{w,h,n}{y}(pf | y, w) = let
    prval before = mul_make{y,w}()
    prval () = mul_nat_nat_nat(before)
    prval after = mul_make{h - y - 1,w}()
    prval () = mul_nat_nat_nat(after)
    prval () = mul_isfun(mul_distribute2(mul_add_const{1}(before), after), pf)
    prval () = mul_elim(before)
in
    arith_mul{y,w}(y, w)
end

fn{} level(b: byte):<> uint = g0int2uint_int_uint(byte_nat(b))

implement run_fill{b,n,c}(frame, b, n, p) = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        n: int(n),
        i: int(i),
        p: Pixel
    ):<!wrt> void =
        if i < n then let
            val () = array_set_at_gint<Pixel>(frame, b + i, p)
        in
            each(frame, b, n, i + 1, p)
        end else
            ()
in
    each(frame, b, n, 0, p)
end

implement run_ink{b,n,c}(frame, b, n, k, seal) = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        n: int(n),
        i: int(i),
        k: Ink,
        seal: uint
    ):<!wrt> void =
        if i < n then let
            val below = array_get_at_gint<Pixel>(frame, b + i)
            val () = array_set_at_gint<Pixel>(frame, b + i, over_ink(below, k, seal))
        in
            each(frame, b, n, i + 1, k, seal)
        end else
            ()
in
    each(frame, b, n, 0, k, seal)
end

implement run_paint(frame, b, n, k, seal) =
    if ink_hides(k) then
        run_fill(frame, b, n, ink_pixel(k) lor seal)
    else if ink_is_clear(k) then
        ()
    else
        run_ink(frame, b, n, k, seal)

implement run_cover{m}{b,s,n,c,e}(frame, b, texels, s, n, color, seal) = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        texels: !arrayptr(byte, m, e),
        s: int(s),
        n: int(n),
        i: int(i),
        red_blue: uint,
        green: uint,
        seal: uint
    ):<!wrt> void =
        if i < n then let
            val cover = level(arrayptr_get_at(texels, s + i))
            val below = array_get_at_gint<Pixel>(frame, b + i)
            val () = array_set_at_gint<Pixel>(
                frame,
                b + i,
                over_cover(below, red_blue, green, cover, seal)
            )
        in
            each(frame, b, texels, s, n, i + 1, red_blue, green, seal)
        end else
            ()
in
    each(frame, b, texels, s, n, 0, color land 0xFF00FFu, (color >> 8) land 255u, seal)
end

implement run_cover_thin{m}{b,s,n,c,e}(frame, b, texels, s, n, color, seal) = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        texels: !arrayptr(byte, m, e),
        s: int(s),
        n: int(n),
        i: int(i),
        red: uint,
        green: uint,
        blue: uint,
        alpha: uint,
        seal: uint
    ):<!wrt> void =
        if i < n then let
            val weight = weight_of(alpha, level(arrayptr_get_at(texels, s + i)))
            val below = array_get_at_gint<Pixel>(frame, b + i)
            val () = array_set_at_gint<Pixel>(
                frame,
                b + i,
                over_weight(below, red, green, blue, weight, seal)
            )
        in
            each(frame, b, texels, s, n, i + 1, red, green, blue, alpha, seal)
        end else
            ()
in
    each(
        frame,
        b,
        texels,
        s,
        n,
        0,
        (color >> 16) land 255u,
        (color >> 8) land 255u,
        color land 255u,
        color >> 24,
        seal
    )
end

implement run_picture{m}{b,s,n,c,e}(frame, b, texels, s, n, seal) = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        texels: !arrayptr(Pixel, m, e),
        s: int(s),
        n: int(n),
        i: int(i),
        seal: uint
    ):<!wrt> void =
        if i < n then let
            val texel = arrayptr_get_at(texels, s + i)
            val weight = weight_of(255u, texel >> 24)
            val red = (texel >> 16) land 255u
            val green = (texel >> 8) land 255u
            val blue = texel land 255u
            val below = array_get_at_gint<Pixel>(frame, b + i)
            val () = array_set_at_gint<Pixel>(
                frame,
                b + i,
                over_weight(below, red, green, blue, weight, seal)
            )
        in
            each(frame, b, texels, s, n, i + 1, seal)
        end else
            ()
in
    each(frame, b, texels, s, n, 0, seal)
end

implement run_copy{m}{b,s,n,c,e}(frame, b, target, s, n) = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        target: !arrayptr(Pixel, m, e),
        s: int(s),
        n: int(n),
        i: int(i)
    ):<!wrt> void =
        if i < n then let
            val p = array_get_at_gint<Pixel>(frame, b + i)
            val () = arrayptr_set_at(target, s + i, p)
        in
            each(frame, b, target, s, n, i + 1)
        end else
            ()
in
    each(frame, b, target, s, n, 0)
end

implement run_seal{b,n,c}(frame, b, n) = let
    fun each{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        n: int(n),
        i: int(i)
    ):<!wrt> void =
        if i < n then let
            val p = array_get_at_gint<Pixel>(frame, b + i)
            val () = array_set_at_gint<Pixel>(frame, b + i, p lor PIXEL_SEAL)
        in
            each(frame, b, n, i + 1)
        end else
            ()
in
    each(frame, b, n, 0)
end
