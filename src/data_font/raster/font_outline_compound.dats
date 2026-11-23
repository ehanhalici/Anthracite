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
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_outline_simple.sats"
staload "data_font/raster/private/font_outline_compound.sats"


fun outline_span(f: !Font, gid: int): SfntSpan = let
  val start = loca_at(f,gid)
  val finish = loca_at(f,iadd(gid,1))
in @{offset=iadd(font_get_glyf_off(f),start),length=isub(finish,start)} end

fun translate_points {n,i:nat | i + n <= POINT_LIMIT} .<n>. (
  n: int(n), f: !Font, i: int(i), dx: int, dy: int
): void =
  if n = 0 then () else let
    val () = pt_set(f,i,iadd(pt_x(f,i),dx),iadd(pt_y(f,i),dy),pt_on(f,i))
  in translate_points(n-1,f,i+1,dx,dy) end

(* The matching points pa and pb come from the component record: one check that pa lies in
   the parent's points and pb in the child's (below the current count), else no alignment. *)
fun align_points {c,fin:nat | c <= fin; fin <= POINT_LIMIT} (
  f: !Font, parent: PointCount, child: int(c), finish: int(fin), pa: int, pb: int
): void = let
  val a = airlock_int(pa)
  val b = airlock_int(pb)
in
  if a < parent then ()
  else if a >= child then ()
  else if b < child then ()
  else if b >= finish then ()
  else translate_points(finish - child,f,child,
    isub(pt_x(f,a),pt_x(f,b)),isub(pt_y(f,a),pt_y(f,b)))
end

fun align_component(f: !Font, placement: ComponentPlacement, parent: PointCount, child: PointCount): void =
  if not(placement.points) then () else let
      val finish = font_get_point_count(f)
    in
      if finish < child then ()
      else align_points(f,parent,child,finish,iadd(parent,placement.first),iadd(child,placement.second))
    end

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
    else if ilt(span.length,10) then ()
    else if igt(contours,0) then decode_simple(f,iadd(span.offset,10),contours,
      xf.dx,xf.dy,xf.matrix.xx,xf.matrix.yy,xf.matrix.xy,xf.matrix.yx)
    else if ilt(contours,0) then let
      (* span.length >= 10 was just checked, so the rest is never negative; the else arm only keeps the test visible. *)
      val rest = airlock_int(isub(span.length,10))
    in if rest >= 0 then comp_loop(f,span,10,xf,depth,font_get_point_count(f),rest)
      else println! ("event=font_outline_compound status=rejected reason=negative_glyph_length") end
    else () end

and comp_loop {d,k:nat | d <= 8} .<9-d, 1, k, 1>. (
  f: !Font, span: SfntSpan, p: int,
  xf: GlyphTransform, depth: int(d), parent: PointCount, left: int(k)
): void =
  if left = 0 then () else case+ component_at(f,span,p) of
  | ~InvalidComponent() => ()
  | ~ParsedComponent(child) => let
      val () = comp_place(f,child,xf,depth,parent)
    in if child.more then comp_advance(f,span,p,child.next,xf,depth,parent,left) else () end

(* The next component starts past this one, inside the bytes still unread. *)
and comp_advance {d,k:nat | d <= 8} .<9-d, 1, k, 0>. (
  f: !Font, span: SfntSpan, p: int, next: int,
  xf: GlyphTransform, depth: int(d), parent: PointCount, left: int(k)
): void =
  if ile(next,p) then () else let
    val step = airlock_pos(isub(next,p))
  in if step <= left then comp_loop(f,span,next,xf,depth,parent,left - step)
    else () end

and comp_place {d:nat | d <= 8} .<9-d, 0, 0, 0>. (
  f: !Font, child: GlyphComponent, parent_xf: GlyphTransform,
  depth: int(d), parent: PointCount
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
