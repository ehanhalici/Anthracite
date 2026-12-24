(* The loops of cpu_sampled.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_cpu/cpu_ink.sats"
staload _ = "gfx_cpu/cpu_ink.dats"
staload "gfx_cpu/cpu_place.sats"
staload _ = "gfx_cpu/cpu_place.dats"
staload "gfx_cpu/cpu_rows.sats"
staload _ = "gfx_cpu/cpu_rows.dats"
staload "gfx_cpu/cpu_sampled.sats"

(* ---- Coverage ---- *)

fn{} level{m:addr}{e,i:nat | i < e}(texels: !arrayptr(byte, m, e), i: int(i)):<> uint =
    g0int2uint_int_uint(byte_nat(arrayptr_get_at(texels, i)))

(* Mixing by a share leaves eight more bits of fraction: a level mixed both ways is a fine level. *)
fn{} mix(one: uint, two: uint, share: uint):<> uint = one * (TEXEL_SHARES - share) + two * share

(* The weight of a colour of that alpha through a coverage that is a fine level. *)
fn{} weight_mixed(alpha: uint, cover: uint):<> uint =
    ((cover >> 8) * alpha * 256u + 32512u) / 65025u

implement run_cover_between{m}{b,n,c}{w,h,e}(
    pf | frame,
    b,
    n,
    texels,
    w,
    h,
    across,
    down,
    color,
    seal
) = let
    val rows = texels_at(down, h)
    val top = row_start(pf | rows.one, w)
    val low = row_start(pf | rows.two, w)

    fun each{t,u:nat | t + w <= e; u + w <= e}{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        n: int(n),
        i: int(i),
        texels: !arrayptr(byte, m, e),
        w: int(w),
        top: int(t),
        low: int(u),
        share: uint,
        across: Walk,
        color: Pixel,
        seal: uint
    ):<!wrt> void =
        if i < n then let
            val columns = texels_at(walk_at(across, i), w)
            val one = mix(
                level(texels, top + columns.one),
                level(texels, top + columns.two),
                columns.share
            )
            val two = mix(
                level(texels, low + columns.one),
                level(texels, low + columns.two),
                columns.share
            )
            val weight = weight_mixed(color >> 24, mix(one, two, share))
            val red = (color >> 16) land 255u
            val green = (color >> 8) land 255u
            val blue = color land 255u
            val below = array_get_at_gint<Pixel>(frame, b + i)
            val p = over_weight(below, red, green, blue, weight, seal)
            val () = array_set_at_gint<Pixel>(frame, b + i, p)
        in
            each(frame, b, n, i + 1, texels, w, top, low, share, across, color, seal)
        end else
            ()
in
    each(frame, b, n, 0, texels, w, top, low, rows.share, across, color, seal)
end

(* ---- Pictures ---- *)

(* Two channels of a pixel, sixteen bits apart, each with room for a share. *)
macdef PAIR = 0xFF00FFu

(* Four texels mixed across, above and below the place: blue and red, green and alpha. *)
typedef Mixed = @{
    low_above = uint,
    high_above = uint,
    low_below = uint,
    high_below = uint
}

fn{} mixed_at{m:addr}{e,t,u,i,j:nat | t + i < e; t + j < e; u + i < e; u + j < e; e <= SZ_MAX}(
    texels: !arrayptr(Pixel, m, e),
    top: int(t),
    low: int(u),
    one: int(i),
    two: int(j),
    share: uint
):<> Mixed = let
    val a = arrayptr_get_at(texels, top + one)
    val b = arrayptr_get_at(texels, top + two)
    val c = arrayptr_get_at(texels, low + one)
    val d = arrayptr_get_at(texels, low + two)
in
    @{
        low_above = mix(a land PAIR, b land PAIR, share),
        high_above = mix((a >> 8) land PAIR, (b >> 8) land PAIR, share),
        low_below = mix(c land PAIR, d land PAIR, share),
        high_below = mix((c >> 8) land PAIR, (d >> 8) land PAIR, share)
    }
end

(* The lower and the upper channel of a pair, mixed down: fine levels. *)
fn{} lower_mixed(above: uint, below: uint, share: uint):<> uint =
    mix(above land 0xFFFFu, below land 0xFFFFu, share)

fn{} upper_mixed(above: uint, below: uint, share: uint):<> uint =
    mix(above >> 16, below >> 16, share)

(* A fine level times a level of the colour. *)
fn{} tinted(v: uint, tint: uint):<> uint = (v * tint + 127u) / 255u

fn{} mixed_ink(m: Mixed, share: uint, tint: Pixel):<> Ink =
    ink_of_fine(
        tinted(upper_mixed(m.low_above, m.low_below, share), (tint >> 16) land 255u),
        tinted(lower_mixed(m.high_above, m.high_below, share), (tint >> 8) land 255u),
        tinted(lower_mixed(m.low_above, m.low_below, share), tint land 255u),
        tinted(upper_mixed(m.high_above, m.high_below, share), tint >> 24)
    )

implement run_picture_between{m}{b,n,c}{w,h,e}(
    pf | frame,
    b,
    n,
    texels,
    w,
    h,
    across,
    down,
    color,
    seal
) = let
    val rows = texels_at(down, h)
    val top = row_start(pf | rows.one, w)
    val low = row_start(pf | rows.two, w)

    fun each{t,u:nat | t + w <= e; u + w <= e}{i:nat | i <= n} .<n-i>. (
        frame: &(@[Pixel][c]),
        b: int(b),
        n: int(n),
        i: int(i),
        texels: !arrayptr(Pixel, m, e),
        w: int(w),
        top: int(t),
        low: int(u),
        share: uint,
        across: Walk,
        color: Pixel,
        seal: uint
    ):<!wrt> void =
        if i < n then let
            val columns = texels_at(walk_at(across, i), w)
            val m = mixed_at(texels, top, low, columns.one, columns.two, columns.share)
            val below = array_get_at_gint<Pixel>(frame, b + i)
            val p = over_ink(below, mixed_ink(m, share, color), seal)
            val () = array_set_at_gint<Pixel>(frame, b + i, p)
        in
            each(frame, b, n, i + 1, texels, w, top, low, share, across, color, seal)
        end else
            ()
in
    each(frame, b, n, 0, texels, w, top, low, rows.share, across, color, seal)
end
