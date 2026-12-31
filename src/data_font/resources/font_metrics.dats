#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "os/cstr.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Font size and line metric configuration. *)
staload "data_font/private/font_storage.sats"
staload "data_font/private/font_cache.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/private/font_metrics.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"

#include "foundation/quotient.hats"

(* The face's units per em as a divisor: 1 when the face states none. *)
fn divisor(units: SfntUnits):<> [d:pos | d <= 16384] int(d) = if units > 0 then units else 1

(* A line of the face, ascender - descender + line gap, in font units: three metrics of 16 bits. *)
fn line_span(
    asc: SfntMetric,
    desc: SfntMetric,
    lgap: SfntMetric
):<> [s:int | ~98303 <= s; s <= 98302] int(s) = asc - desc + lgap

(* The line metrics of a size, in pixels: a metric of the face (|m| <= 98303 font units) times the
   size (<= FONT_PX_MAX) over the units per em is at most 98303 * 96 pixels, a screen coordinate.
   A negative product truncates toward 0, so it reads as no height (the callers' floor applies). *)
fn scaled_metric{m:nat | m <= 98303}{s:int | ~m <= s; s <= m}(
    metric: int(s),
    px: FontPx,
    units: SfntUnits
):<1> [h:int | h <= 9437088] int(h) = let
    val (pf | numer) = arith_mul_bounded{98303,FONT_PX_MAX}(metric, px)
    prval () = arith_mul_bound_lemma{98303,FONT_PX_MAX}(pf)
in
    if numer < 0 then
        0
    else
        quotient(numer, divisor(units))
end

fn ttf_line_height(
    px: FontPx,
    units: SfntUnits,
    asc: SfntMetric,
    desc: SfntMetric,
    lgap: SfntMetric
):<1> PxNat = let
    val lh0 = scaled_metric{98303}(line_span(asc, desc, lgap), px, units)
in
    if lh0 < 12 then 12 else lh0
end

fn ttf_ascent_px(px: FontPx, units: SfntUnits, asc: SfntMetric):<1> PxNat = let
    val ap = scaled_metric{98303}(asc, px, units)
in
    if ap > 0 then ap else 12
end

implement font_textures_gone(f) = let
    val () = clear_atlas(f)
    val () = clear_cache(f)
in
    drop_tex(f)
end

implement store_ttf_metrics(f) = let
    val want = font_get_px(f)
    val px: FontPx = if want > 0 then want else 16
    val units = font_get_units(f)
    val asc = font_get_ascender(f)
    val desc = font_get_descender(f)
    val lgap = font_get_line_gap(f)
    val () = font_set_px_of(f, px)
    val () = font_set_line_h(f, ttf_line_height(px, units, asc, desc, lgap))
    val () = font_set_ascender_px(f, ttf_ascent_px(px, units, asc))
    val () = font_set_has_ttf(f, On())
in
    font_textures_gone(f)
end

(* The line height of a size from the face's metrics: two pixels more than the size when the face
   states no units per em. *)
fn line_of(f: !Font, px: FontPx):<1> [h:int | h <= 9437088] int(h) = let
    val units = font_get_units(f)
in
    if units > 0 then
        scaled_metric{98303}(
            line_span(font_get_ascender(f), font_get_descender(f), font_get_line_gap(f)),
            px,
            units
        )
    else
        px + 2
end

fn scaled_line_h(f: !Font, px: FontPx):<1> PxNat = let
    val lh0 = line_of(f, px)
in
    if lh0 < px then px else lh0
end

(* The ascender of a size: two pixels less than the size when the face states no units per em. *)
fn ascent_of(f: !Font, px: FontPx):<1> [a:int | a <= 9437088] int(a) = let
    val units = font_get_units(f)
in
    if units > 0 then
        scaled_metric{98303}(font_get_ascender(f), px, units)
    else
        px - 2
end

fn scaled_asc_px(f: !Font, px: FontPx):<1> [a:pos | a <= 9437088] int(a) = let
    val ap = ascent_of(f, px)
in
    if ap > 0 then ap else 12
end

(* The configured or zoomed size: below 8 is 8, above 80 is 80. *)
fn configured_px(p: PxNat):<> [n:int | 8 <= n; n <= 80] int(n) =
    if p < 8 then 8 else if p > 80 then 80 else p

implement font_set_px(f, size) = let
    val px = configured_px(size)
in
    if font_get_px(f) = px then
        ()
    else let
        val lh = scaled_line_h(f, px)
        val ap = scaled_asc_px(f, px)
        val () = font_set_px_of(f, px)
        val () = font_set_line_h(f, if lh < 8 then 8 else lh)
    in
        font_set_ascender_px(f, ap)
    end
end

fn per64{w:nat | w <= ADVANCE26_MAX + 287}(w: int(w)):<> GlyphAdvance = let
    prval () = quotient_mul_le{w}{64}()
in
    arith_ndiv(w, 64)
end

implement glyph_advance_px(adv) = per64(adv + 32)

(* 64 px is at most 6144: (6144 * 2^16 + 16384 / 2) / units fits 32 bits, and FT_DivFix of two
   positive values is this quotient. *)
fn half_divisor{d:pos | d <= 16384}(d: int(d)):<> [h:nat | h <= 8192] int(h) = let
    prval () = quotient_mul_le{d}{2}()
in
    arith_ndiv(d, 2)
end

implement font_ink_size(f) = let
    val px = font_get_px(f)
    val (pf | ink) = arith_mul_bounded{FONT_PX_MAX,DENSITY_MAX}(px, font_get_density(f))
    prval () = arith_mul_nat_bound{FONT_PX_MAX,DENSITY_MAX}(pf)
in
    if ink > 6144 then 6144 else ink
end

implement font_ink_pixel(f) = let
    val ink = font_ink_size(f)
in
    if ink > 0 then
        n_i2d(64 * font_get_px(f)) / n_i2d(ink)
    else
        1.0
end

(* adv of n parts of which own make a whole one: in 64 bits, where the product always fits. *)
fn advance_part{a,n:nat | a <= ADVANCE26_MAX + 255; n <= 6144}{d:pos}(
    adv: int(a),
    n: int(n),
    own: int(d)
):<> Advance26 = let
    prval pf = mul_make{a,n}()
    prval () = arith_mul_nat_bound{ADVANCE26_MAX + 255,6144}(pf)
    val product = llint_mul(g1int2int_int_llint(adv), g1int2int_int_llint(n))
    prval () = quotient_le{a * n,d}()
    val part = llint_ndiv(product, g1int2int_int_llint(own))
in
    if part > 1073740800LL then
        ADVANCE26_MAX_VALUE
    else
        int_of_llint(part)
end

implement ink_advance_px(f, adv) = let
    val ink = font_ink_size(f)
in
    if font_get_density(f) = DENSITY_ONE then
        glyph_advance_px(adv)
    else if ink > 0 then
        glyph_advance_px(advance_part(adv, 64 * font_get_px(f), ink))
    else
        glyph_advance_px(adv)
end

implement font_scale26(f) = let
    val den = divisor(font_get_units(f))
    val (pg | wide) = arith_mul_bounded{65536,6144}(65536, font_ink_size(f))
    prval () = arith_mul_nat_bound{65536,6144}(pg)
in
    g1int2int_int_llint(quotient(wide + half_divisor(den), den))
end

implement font_set_density(f, density) =
    if font_get_density(f) = density then
        ()
    else let
        val () = font_set_density_of(f, density)
    in
        font_textures_gone(f)
    end
