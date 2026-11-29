(* Private capability contract: Quadratic contour expansion and edge construction. *)
staload "mem.sats"
staload "flag.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

staload "data_font/private/font_storage.sats"

(* Edges of the nends contours / bounding box of the n decoded points. *)
fun contours(f: !Font, nends: ContourCount, minx: int, maxy: int, sc: double): void
fun cff_contours(f: !Font, nends: ContourCount, minx: int, maxy: int, sc: double): void
fun bbox(
    f: !Font,
    n: PointCount,
    minx: &int >> _,
    miny: &int >> _,
    maxx: &int >> _,
    maxy: &int >> _
): void
