#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "core_render/gl.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"



(* Composing TrueType component outlines. *)
staload "data_font/resources/private/font_storage.sats"
staload "data_font/raster/private/font_outline_simple.sats"
staload "data_font/raster/private/font_outline_compound.sats"

fun outline_exhausted(): void = anth_die_void()

fun outline_span(f: !Font, gid: int): SfntSpan = let
  val start = loca_at(f,gid)
  val finish = loca_at(f,iadd(gid,1))
in @{offset=iadd(font_get_glyf_off(f),start),length=isub(finish,start)} end

fun translate_points {n:nat} .<n>. (
  n: int(n), f: !Font, i: int, dx: int, dy: int
): void =
  if n = 0 then () else let
    val () = pt_set(f,i,iadd(pt_x(f,i),dx),iadd(pt_y(f,i),dy),pt_on(f,i))
  in translate_points(n-1,f,iadd(i,1),dx,dy) end

fun align_component(f: !Font, placement: ComponentPlacement, parent: int, child: int): void =
  if not(placement.points) then () else let
      val finish = font_get_point_count(f)
      val pa = iadd(parent,placement.first)
      val pb = iadd(child,placement.second)
    in if ilt(pa,parent) orelse ige(pa,child) orelse ilt(pb,child) orelse ige(pb,finish)
      then outline_exhausted()
      else translate_points(airlock_nat(isub(finish,child)),f,child,
        isub(pt_x(f,pa),pt_x(f,pb)),isub(pt_y(f,pa),pt_y(f,pb))) end

(* Component glyphs nest at most 8 levels deep: the depth is the first
   measure. Within a level load_glyph > comp_loop > comp_place, and comp_loop
   walks the glyph's bytes, so the bytes still unread are its last measure. *)
fun load_glyph {d:nat | d <= 9} .<9-d, 2, 0, 0>. (
  f: !Font, gid: int, xf: GlyphTransform, depth: int(d)
): void =
  if depth > 8 then ()
  else if ilt(gid,0) orelse ige(gid,font_get_glyph_count(f)) then ()
  else let
    val span = outline_span(f,gid)
    val contours = file_i16(f,span.offset)
  in if ieq(span.length,0) then ()
    else if ilt(span.length,10) then outline_exhausted()
    else if igt(contours,0) then decode_simple(f,iadd(span.offset,10),contours,
      xf.dx,xf.dy,xf.matrix.xx,xf.matrix.yy,xf.matrix.xy,xf.matrix.yx)
    else if ilt(contours,0) then comp_loop(f,span,10,xf,depth,font_get_point_count(f),
      airlock_nat(isub(span.length,10)))
    else () end

and comp_loop {d,k:nat | d <= 8} .<9-d, 1, k, 1>. (
  f: !Font, span: SfntSpan, p: int,
  xf: GlyphTransform, depth: int(d), parent: int, left: int(k)
): void =
  if left = 0 then outline_exhausted() else case+ component_at(f,span,p) of
  | ~InvalidComponent() => outline_exhausted()
  | ~ParsedComponent(child) => let
      val () = comp_place(f,child,xf,depth,parent)
    in if child.more then comp_advance(f,span,p,child.next,xf,depth,parent,left) else () end

(* The next component starts past this one, inside the bytes still unread. *)
and comp_advance {d,k:nat | d <= 8} .<9-d, 1, k, 0>. (
  f: !Font, span: SfntSpan, p: int, next: int,
  xf: GlyphTransform, depth: int(d), parent: int, left: int(k)
): void =
  if ile(next,p) then outline_exhausted() else let
    val step = airlock_pos(isub(next,p))
  in if step <= left then comp_loop(f,span,next,xf,depth,parent,left - step)
    else outline_exhausted() end

and comp_place {d:nat | d <= 8} .<9-d, 0, 0, 0>. (
  f: !Font, child: GlyphComponent, parent_xf: GlyphTransform,
  depth: int(d), parent: int
): void = let
    val base = font_get_point_count(f)
    val xf = glyph_component_transform(parent_xf,child)
    val () = load_glyph(f,child.glyph,xf,depth + 1)
  in align_component(f,child.placement,parent,base) end

implement load_ttf_outline(f, gid) = let
  val () = font_set_point_count(f, 0)
  val () = font_set_contour_count(f, 0)
  val () = font_set_edge_count(f, 0)
  val () = load_glyph(f,gid,glyph_identity(),0)
in
end
