(* The arithmetic of cpu_ink.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "os/cstr.sats"
staload "gfx_cpu/cpu_ink.sats"

(* Two channels of a pixel, sixteen bits apart. *)
macdef PAIR = 0xFF00FFu
(* Half a level of both, for the rounding. *)
macdef PAIR_HALF = 0x800080u

implement{} pixel_of_color(c) = (c >> 8) lor (c << 24)

implement{} pixel_of_rgba(word) =
    (word land 0xFF00FF00u) lor ((word >> 16) land 255u) lor ((word land 255u) << 16)

macdef HALF_LEVEL = 0x8000u
macdef WHOLE_WEIGHT = 65536u

(* The weight of an alpha that is a fine level. *)
fn weight_of_fine(alpha: uint):<> uint = (alpha + 127u) / 255u

(* A fine level, to 1/256 of a level, by a weight. *)
fn fine_weighted(v: uint, weight: uint):<> uint = ((v + 128u) >> 8) * weight >> 8

implement ink_of_fine(red, green, blue, alpha) = let
    val weight = weight_of_fine(alpha)
in
    @{
        blue = fine_weighted(blue, weight) + HALF_LEVEL,
        green = fine_weighted(green, weight) + HALF_LEVEL,
        red = fine_weighted(red, weight) + HALF_LEVEL,
        alpha = fine_weighted(alpha, weight) + HALF_LEVEL,
        keep = WHOLE_WEIGHT - weight
    }
end

fn fine_of_level(level: uint):<> uint = (level land 255u) << 16

implement ink_of_pixel(p) =
    ink_of_fine(
        fine_of_level(p >> 16),
        fine_of_level(p >> 8),
        fine_of_level(p),
        fine_of_level(p >> 24)
    )

fn share_of(level: uint):<> double = n_i2d(g0uint2int_uint_int(level land 255u)) / 255.0

implement shares_of_pixel(p) =
    @{
        red = share_of(p >> 16),
        green = share_of(p >> 8),
        blue = share_of(p),
        alpha = share_of(p >> 24)
    }

fn between(a: double, b: double, t: double):<> double = a + (b - a) * t

implement shares_between(a, b, t) =
    @{
        red = between(a.red, b.red, t),
        green = between(a.green, b.green, t),
        blue = between(a.blue, b.blue, t),
        alpha = between(a.alpha, b.alpha, t)
    }

implement shares_multiplied(c) =
    @{red = c.red * c.alpha, green = c.green * c.alpha, blue = c.blue * c.alpha, alpha = c.alpha}

(* A share as a fine level, to the nearest. *)
fn fine_of_share(v: double):<> uint = g0int2uint_int_uint(n_d2i(v * 16711680.0 + 0.5))

implement ink_of_shares(c) =
    @{
        blue = fine_of_share(c.blue) + HALF_LEVEL,
        green = fine_of_share(c.green) + HALF_LEVEL,
        red = fine_of_share(c.red) + HALF_LEVEL,
        alpha = fine_of_share(c.alpha * c.alpha) + HALF_LEVEL,
        keep = WHOLE_WEIGHT - weight_of_fine(fine_of_share(c.alpha))
    }

implement{} ink_hides(k) = k.keep = 0u

implement{} ink_is_clear(k) = k.keep = WHOLE_WEIGHT

implement{} ink_pixel(k) =
    (k.blue >> 16) lor ((k.green >> 8) land 0xFF00u) lor (k.red land 0xFF0000u) lor ((k.alpha land 0xFF0000u) << 8)

implement{} over_ink(below, k, seal) = let
    val blue = ((below land 255u) * k.keep + k.blue) >> 16
    val green = ((((below >> 8) land 255u) * k.keep + k.green) >> 8) land 0xFF00u
    val red = (((below >> 16) land 255u) * k.keep + k.red) land 0xFF0000u
    val alpha = (((below >> 24) * k.keep + k.alpha) land 0xFF0000u) << 8
in
    blue lor green lor red lor alpha lor seal
end

(* x / 255 to the nearest is (x + 128 + (x + 128) / 256) / 256 for a product of two levels; both
   channels of a pair stay inside their sixteen bits. The alpha laid over is the coverage itself. *)
implement{} over_cover(below, red_blue, green, cover, seal) = let
    val keep = 255u - cover
    val low = red_blue * cover + (below land PAIR) * keep + PAIR_HALF
    val high = ((cover << 16) lor green) * cover + ((below >> 8) land PAIR) * keep + PAIR_HALF
    val low = ((low + ((low >> 8) land PAIR)) >> 8) land PAIR
    val high = (high + ((high >> 8) land PAIR)) land 0xFF00FF00u
in
    low lor high lor seal
end

implement{} over_weight(below, red, green, blue, weight, seal) = let
    val keep = WHOLE_WEIGHT - weight
    val alpha = (weight * 255u + HALF_LEVEL) >> 16
    val blue = (blue * weight + (below land 255u) * keep + HALF_LEVEL) >> 16
    val green = ((green * weight + ((below >> 8) land 255u) * keep + HALF_LEVEL) >> 8) land 0xFF00u
    val red = (red * weight + ((below >> 16) land 255u) * keep + HALF_LEVEL) land 0xFF0000u
    val alpha = ((alpha * weight + (below >> 24) * keep + HALF_LEVEL) land 0xFF0000u) << 8
in
    blue lor green lor red lor alpha lor seal
end

(* 65536 / (255 * 255) is 1 + 1 / 128 + 1 / 16384 but for 1 / 100000; the whole share is 65536. *)
implement{} weight_of(alpha, cover) = let
    val product = alpha * cover
in
    product + (product >> 7) + (product >> 14)
end
