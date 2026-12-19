#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"
#include "foundation/saturating.hats"

(* Composing TrueType component outlines. *)
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_outline_simple.sats"
staload "data_font/raster/private/font_outline_compound.sats"

(* The glyph the outline load asks for is an id read at the single place it enters (load_ttf_outline);
   a component names its glyph with a 16-bit word. *)
fun translate_points{n,i:nat | i + n <= POINT_LIMIT} .<n>. (
    n: int(n),
    f: !Font,
    i: int(i),
    dx: int,
    dy: int
):<1> void =
    if n = 0 then
        ()
    else let
        val () = pt_set(
            f,
            i,
            saturating_sum(pt_x(f, i), dx),
            saturating_sum(pt_y(f, i), dy),
            pt_on(f, i)
        )
    in
        translate_points(n - 1, f, i + 1, dx, dy)
    end

(* The matching points pa and pb come from the component record: one check that pa lies in
   the parent's points and pb in the child's (below the current count), else no alignment. *)
fn align_points{pa,pb,c,fin,par:nat | c <= fin; fin <= POINT_LIMIT}(
    f: !Font,
    parent: int(par),
    child: int(c),
    finish: int(fin),
    pa: int(pa),
    pb: int(pb)
):<1> void =
    if pa < parent then
        ()
    else if pa >= child then
        ()
    else if pb < child then
        ()
    else if pb >= finish then
        ()
    else
        translate_points(
            finish - child,
            f,
            child,
            saturating_diff(pt_x(f, pa), pt_x(f, pb)),
            saturating_diff(pt_y(f, pa), pt_y(f, pb))
        )

(* The placement arguments are 16-bit values: the matching points parent + first and child + second
   are compared with the point counts once, a negative one is no alignment. *)
fn align_component{par,c:nat | par <= POINT_LIMIT; c <= POINT_LIMIT}(
    f: !Font,
    placement: ComponentPlacement,
    parent: int(par),
    child: int(c)
):<1> void =
    if not(placement.points) then
        ()
    else let
        val finish = font_get_point_count(f)
        val pa = parent + placement.first
        val pb = child + placement.second
    in
        if finish < child then
            ()
        else if pa < 0 then
            ()
        else if pb < 0 then
            ()
        else
            align_points(f, parent, child, finish, pa, pb)
    end

(* Component glyphs nest at most 8 levels deep: the depth is the first
   measure. Within a level load_glyph > comp_loop > comp_place, and comp_loop
   walks the glyph's bytes, so the bytes still unread are its last measure. *)
fun load_glyph{d,g:nat | d <= 9} .<9-d,2,0,0>. (
    f: !Font,
    gid: int(g),
    xf: GlyphTransform,
    depth: int(d)
):<1> void =
    if depth > 8 then
        println!(
            "event=font_outline_compound status=rejected reason=component_depth fallback=empty_glyph"
        )
    else let
        val win = glyph_location(f, gid)
    in
        if win.length = 0 then
            ()
        else if win.length < 10 then
            println!(
                "event=font_outline_compound status=rejected reason=glyph_header_truncated fallback=empty_glyph"
            )
        else let
            val contours = file_i16_at(f, win.image, win.offset)
        in
            if contours > 0 then
                decode_simple(
                    f,
                    win.image,
                    win.offset,
                    win.length,
                    contours,
                    xf.dx,
                    xf.dy,
                    xf.matrix.xx,
                    xf.matrix.yy,
                    xf.matrix.xy,
                    xf.matrix.yx
                )
            else if contours < 0 then
                comp_loop(
                    f,
                    win.image,
                    win.offset,
                    win.length,
                    10,
                    xf,
                    depth,
                    font_get_point_count(f)
                )
            else
                ()
        end
    end

and comp_loop{d,n,o,l,p:nat | d <= 8; o + l <= n; p <= l} .<9-d,1,l-p,1>. (
    f: !Font,
    n: int(n),
    o: int(o),
    l: int(l),
    p: int(p),
    xf: GlyphTransform,
    depth: int(d),
    parent: PointCount
):<1> void =
    case+ component_at(f, n, o, l, p) of
    | ~InvalidComponent() => println!(
            "event=font_outline_compound status=rejected reason=invalid_component fallback=remaining_components_dropped"
        )
    | ~ParsedComponent(child) => let
            val () = comp_place(f, child, xf, depth, parent)
        in
            if child.more then
                comp_loop(f, n, o, l, child.next, xf, depth, parent)
            else
                ()
        end

and comp_place{d:nat | d <= 8} .<9-d,0,0,0>. (
    f: !Font,
    child: GlyphComponent,
    parent_xf: GlyphTransform,
    depth: int(d),
    parent: PointCount
):<1> void = let
    val base = font_get_point_count(f)
    val xf = glyph_component_transform(parent_xf, child)
    val () = load_glyph(f, child.glyph, xf, depth + 1)
in
    align_component(f, child.placement, parent, base)
end

implement load_ttf_outline(f, gid) = let
    val () = font_set_point_count(f, 0)
    val () = font_set_contour_count(f, 0)
    val () = font_set_edge_count(f, 0)
in
    load_glyph(f, gid, glyph_identity(), 0)
end
