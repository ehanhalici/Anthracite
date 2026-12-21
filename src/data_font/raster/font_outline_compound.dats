#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
staload "flag.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"

(* Composing TrueType component outlines the way FreeType's loader does (freetype-2.14.3
   src/truetype/ttgload.c): a component's points are loaded, scaled, then transformed and moved
   (TT_Process_Composite_Component), and the glyph's phantom points decide its origin. *)
staload "data_font/raster/font_fixed.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_outline_simple.sats"
staload "data_font/raster/private/font_outline_compound.sats"
#include "data_font/raster/private/font_outline_offset.hats"

(* A phantom point's x in font units: the glyph's xMin less its left side bearing, plus at most
   its advance (ttgload.c 1339); at the size, the same times the largest scale. *)
stadef PHANTOM_UNITS = 131070
stadef PHANTOM_MAX = 805310464
typedef Phantom = [v:int | ~PHANTOM_MAX <= v; v <= PHANTOM_MAX] int(v)

(* The horizontal phantom points pp1 and pp2 of a glyph at the size. *)
typedef GlyphPhantom = @{
    left = Phantom,
    right = Phantom
}

(* The phantom points of a glyph at a scale (pp1 and pp2): the box's left less the left side
   bearing, and that plus the advance, each scaled on its own. *)
fn phantom_of{g:nat}(f: !Font, gid: int(g), xmin: SfntMetric, scale: FtScale):<1> GlyphPhantom = let
    val m = hmtx_metrics(f, gid)
    val left = xmin - m.bearing
    val right = left + m.advance
in
    @{
        left = int_of_llint(ft_mulfix{PHANTOM_UNITS,FT_SCALE_MAX,PHANTOM_MAX}(
            g1int2int_int_llint(left),
            scale
        )),
        right = int_of_llint(ft_mulfix{PHANTOM_UNITS,FT_SCALE_MAX,PHANTOM_MAX}(
            g1int2int_int_llint(right),
            scale
        ))
    }
end

(* Points i .. i + n - 1 moved by (dx, dy). *)
fun move_points{n,i:nat | i + n <= POINT_LIMIT} .<n>. (
    n: int(n),
    f: !Font,
    i: int(i),
    dx: OutlineShift,
    dy: OutlineShift
):<1> void =
    if n = 0 then
        ()
    else let
        val () = pt_set(
            f,
            i,
            outline26_sum(outline26_of(pt_x(f, i)), dx),
            outline26_sum(outline26_of(pt_y(f, i)), dy),
            pt_on(f, i)
        )
    in
        move_points(n - 1, f, i + 1, dx, dy)
    end

(* FT_Vector_Transform of one coordinate pair by a 16.16 matrix row: x a + y b. *)
fn row_of(x: Outline26, y: Outline26, a: Fixed1616, b: Fixed1616):<> Outline26 =
    outline26_sum(
        int_of_llint(ft_mulfix{OUTLINE_26_MAX,131072,65536}(
            g1int2int_int_llint(x),
            g1int2int_int_llint(a)
        )),
        int_of_llint(ft_mulfix{OUTLINE_26_MAX,131072,65536}(
            g1int2int_int_llint(y),
            g1int2int_int_llint(b)
        ))
    )

(* FT_Outline_Transform of points i .. i + n - 1. *)
fun transform_points{n,i:nat | i + n <= POINT_LIMIT} .<n>. (
    n: int(n),
    f: !Font,
    i: int(i),
    m: GlyphMatrix
):<1> void =
    if n = 0 then
        ()
    else let
        val x = outline26_of(pt_x(f, i))
        val y = outline26_of(pt_y(f, i))
        val () = pt_set(f, i, row_of(x, y, m.xx, m.xy), row_of(x, y, m.yx, m.yy), pt_on(f, i))
    in
        transform_points(n - 1, f, i + 1, m)
    end

fn fixed_abs(a: Fixed1616):<> [m:nat | m <= 131072] int(m) = if a < 0 then ~a else a

(* FT_Hypot(a, b) for the matrix entries of one axis, on an axis exactly (|a| or |b|, FreeType's
   FT_Vector_Length shortcut); a skewed matrix keeps the offset unscaled (FreeType's CORDIC length
   is not carried: no face we load has a component transform). *)
fn mac_scaled{v:int | ~32768 <= v; v <= 65535}(
    v: int(v),
    a: Fixed1616,
    b: Fixed1616
):<> [r:int | ~262144 <= r; r <= 262144] int(r) =
    if b = 0 then
        int_of_llint(ft_mulfix{65535,131072,131070}(
            g1int2int_int_llint(v),
            g1int2int_int_llint(fixed_abs(a))
        ))
    else if a = 0 then
        int_of_llint(ft_mulfix{65535,131072,131070}(
            g1int2int_int_llint(v),
            g1int2int_int_llint(fixed_abs(b))
        ))
    else
        v

(* An xy offset in pixels (26.6): scaled by the transform when the record asks for it, then by the
   size (TT_Process_Composite_Component). *)
fn offset_26{v:int | ~262144 <= v; v <= 262144}(v: int(v), scale: FtScale):<> OutlineShift =
    int_of_llint(ft_mulfix{262144,FT_SCALE_MAX,OUTLINE_SHIFT_MAX}(g1int2int_int_llint(v), scale))

fn offset_x(c: GlyphComponent, scale: FtScale):<> OutlineShift = let
    val p = c.placement
in
    case+ c.scale of
    | ComponentUnscaled() => offset_26(p.first, scale)
    | ComponentScaled() => (
            case+ p.mode of
            | UnscaledOffset() => offset_26(p.first, scale)
            | ScaledOffset() => offset_26(mac_scaled(p.first, c.matrix.xx, c.matrix.xy), scale)
        )
end

fn offset_y(c: GlyphComponent, scale: FtScale):<> OutlineShift = let
    val p = c.placement
in
    case+ c.scale of
    | ComponentUnscaled() => offset_26(p.second, scale)
    | ComponentScaled() => (
            case+ p.mode of
            | UnscaledOffset() => offset_26(p.second, scale)
            | ScaledOffset() => offset_26(mac_scaled(p.second, c.matrix.yy, c.matrix.yx), scale)
        )
end

(* The component's points base .. finish - 1 moved by (dx, dy) unless both are 0. *)
fn move_component{base,fin:nat | base <= fin; fin <= POINT_LIMIT}(
    f: !Font,
    base: int(base),
    finish: int(fin),
    dx: OutlineShift,
    dy: OutlineShift
):<1> void =
    if dx = 0 then (
        if dy = 0 then
            ()
        else
            move_points(finish - base, f, base, dx, dy)
    ) else
        move_points(finish - base, f, base, dx, dy)

(* Point matching: the component's point base + second moved onto the glyph's point start + first
   (both counted in the outline as loaded so far). A pair outside the points leaves the component
   where it is. *)
fn match_points{st,base,fin:nat | st <= base; base <= fin; fin <= POINT_LIMIT}(
    f: !Font,
    placement: ComponentPlacement,
    start: int(st),
    base: int(base),
    finish: int(fin)
):<1> void = let
    val k = start + placement.first
    val l = base + placement.second
in
    if k < start then
        ()
    else if k >= base then
        ()
    else if l < base then
        ()
    else if l >= finish then
        ()
    else
        move_component(
            f,
            base,
            finish,
            outline26_of(pt_x(f, k)) - outline26_of(pt_x(f, l)),
            outline26_of(pt_y(f, k)) - outline26_of(pt_y(f, l))
        )
end

(* TT_Process_Composite_Component: the transform, then the offset or the point match. *)
fn place_component{st,base,fin:nat | st <= base; base < fin; fin <= POINT_LIMIT}(
    f: !Font,
    c: GlyphComponent,
    scale: FtScale,
    start: int(st),
    base: int(base),
    finish: int(fin)
):<1> void = let
    val () =
        case+ c.scale of
        | ComponentUnscaled() => ()
        | ComponentScaled() => transform_points(finish - base, f, base, c.matrix)
in
    if c.placement.points then
        match_points(f, c.placement, start, base, finish)
    else
        move_component(f, base, finish, offset_x(c, scale), offset_y(c, scale))
end

(* Component glyphs nest at most 8 levels deep: the depth is the first
   measure. Within a level load_glyph > comp_loop > comp_place, and comp_loop
   walks the glyph's bytes, so the bytes still unread are its last measure.
   Each answers the phantom points of what it loaded. *)
fun load_glyph{d,g:nat | d <= 9} .<9-d,2,0,0>. (
    f: !Font,
    gid: int(g),
    scale: FtScale,
    depth: int(d)
):<1> GlyphPhantom =
    if depth > 8 then let
        val () = println!(
            "event=font_outline_compound status=rejected reason=component_depth fallback=empty_glyph"
        )
    in
        phantom_of(f, gid, 0, scale)
    end else let
        val win = glyph_location(f, gid)
    in
        if win.length = 0 then
            phantom_of(f, gid, 0, scale)
        else if win.length < 10 then let
            val () = println!(
                "event=font_outline_compound status=rejected reason=glyph_header_truncated fallback=empty_glyph"
            )
        in
            phantom_of(f, gid, 0, scale)
        end else let
            val contours = file_i16_at(f, win.image, win.offset)
        in
            if contours = 0 then
                (* ttgload.c 1534: a glyph without contours has an empty box *)
                phantom_of(f, gid, 0, scale)
            else let
                val own = phantom_of(
                    f,
                    gid,
                    file_i16_at(f, win.image, offset_in(win.image, win.offset, 2)),
                    scale
                )
            in
                if contours > 0 then let
                    val () = decode_simple(f, win.image, win.offset, win.length, contours, scale)
                in
                    own
                end else
                    comp_loop(
                        f,
                        win.image,
                        win.offset,
                        win.length,
                        10,
                        scale,
                        depth,
                        font_get_point_count(f),
                        own
                    )
            end
        end
    end

(* The phantom points stay the glyph's own unless a component says USE_MY_METRICS: then they are
   that component's (the last one that says so), as FreeType keeps them. *)
and comp_loop{d,n,o,l,p:nat | d <= 8; o + l <= n; p <= l} .<9-d,1,l-p,1>. (
    f: !Font,
    n: int(n),
    o: int(o),
    l: int(l),
    p: int(p),
    scale: FtScale,
    depth: int(d),
    start: PointCount,
    metrics: GlyphPhantom
):<1> GlyphPhantom =
    case+ component_at(f, n, o, l, p) of
    | ~InvalidComponent() => let
            val () = println!(
                "event=font_outline_compound status=rejected reason=invalid_component fallback=remaining_components_dropped"
            )
        in
            metrics
        end
    | ~ParsedComponent(child) => let
            val next = comp_place(f, child, scale, depth, start, metrics)
        in
            if child.more then
                comp_loop(f, n, o, l, child.next, scale, depth, start, next)
            else
                next
        end

and comp_place{d:nat | d <= 8} .<9-d,0,0,0>. (
    f: !Font,
    child: GlyphComponent,
    scale: FtScale,
    depth: int(d),
    start: PointCount,
    metrics: GlyphPhantom
):<1> GlyphPhantom = let
    val base = font_get_point_count(f)
    val pp = load_glyph(f, child.glyph, scale, depth + 1)
    val finish = font_get_point_count(f)
    val () =
        if finish <= base then
            ()
        else if start > base then
            ()
        else
            place_component(f, child, scale, start, base, finish)
in
    if child.use_metrics then pp else metrics
end

implement load_ttf_outline(f, gid, scale) = let
    val () = font_set_point_count(f, 0)
    val () = font_set_contour_count(f, 0)
    val pp = load_glyph(f, gid, scale, 0)
    val left = pp.left
    (* ttgload.c 2582: the outline moved so that pp1 is the origin *)
    val () =
        if left = 0 then
            ()
        else
            move_points(font_get_point_count(f), f, 0, ~left, 0)
in
    advance26_of(g1int2int_int_llint(pp.right) - g1int2int_int_llint(left))
end
