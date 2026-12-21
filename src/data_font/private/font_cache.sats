(* Private capability contract: Glyph cache probing and entry management. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_font/private/font_cache_types.sats"
staload "foundation/pixel.sats"
staload "data_text/unicode/unicode_property.sats"

fun clear_cache(f: !Font):<1> void
fun fill_g{x,y,w,h:nat | GLYPH_BOX(x,y,w,h)}(
    g: &gmet >> _,
    ax: GlyphAdvance,
    bx: Px,
    top: Px,
    bw: int(w),
    bh: int(h),
    x0: int(x),
    y0: int(y)
):<!wrt> void
(* 1 when the cache holds the glyph (g is then its metrics), else 0 and an empty g. *)
fun cache_get(f: !Font, cp: PropertyScalar, g: &gmet >> _):<1> natLte(1)
fun cache_put(f: !Font, cp: PropertyScalar, g: &gmet):<1> void
fun cache_get_key(f: !Font, key: FontCacheKey, g: &gmet >> _):<1> natLte(1)
fun cache_put_key(f: !Font, key: FontCacheKey, g: &gmet):<1> void
