(* Private capability contract: Glyph cache probing and entry management. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_font/private/font_cache_types.sats"

fun clear_cache(f: !Font):<1> void
fun fill_g(
    g: &gmet >> _,
    ax: GlyphAdvance,
    bx: int,
    top: int,
    bw: int,
    bh: int,
    x0: int,
    y0: int
):<!wrt> void
fun cache_get(f: !Font, cp: int, g: &gmet >> _):<1> int
fun cache_put(f: !Font, cp: int, g: &gmet):<1> void
fun cache_get_key(f: !Font, key: FontCacheKey, g: &gmet >> _):<1> int
fun cache_put_key(f: !Font, key: FontCacheKey, g: &gmet):<1> void
