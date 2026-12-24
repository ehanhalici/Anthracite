(* The clips and the colour channels every drawing backend shares: gfx/draw_types.sats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "gfx/draw_types.sats"

(* The end of a clip along an axis, start + extent, in 64 bits. A negative extent draws nothing:
   the clip end never precedes its start. *)
fn clip_end{s,e:int | ~DRAW_PLACE_MAX <= s; s <= DRAW_PLACE_MAX; e <= WINDOW_Y_MAX}(
    start: int(s),
    extent: int(e)
):<> [r:int | r == s + max(0,e)] llint(r) =
    (* clamp: a negative extent draws nothing: the clip end never precedes its start *)
    llint_add(llint_of_int(start), llint_of_int(max(0, extent)))

(* The earlier of two ends. *)
fn llint_earlier{a,b:int}(
    a: llint(a),
    b: llint(b)
):<> [f:int | f <= a; f <= b; f == a || f == b] llint(f) = if a < b then a else b

(* The length of the overlap of two clips along an axis, from the later start to the earlier end;
   0 when they do not meet. It is at most the parent's extent. *)
fn clip_overlap
    {ps,pe,cs,ce:int |
        ~DRAW_PLACE_MAX <= ps;
        ps <= DRAW_PLACE_MAX;
        ~DRAW_PLACE_MAX <= cs;
        cs <= DRAW_PLACE_MAX;
        0 <= pe;
        pe <= PX_MAX;
        ce <= WINDOW_Y_MAX
    }
(
    parent_start: int(ps),
    parent_extent: int(pe),
    child_start: int(cs),
    child_extent: int(ce)
):<> [r:nat | r <= pe] int(r) = let
    val a = clip_end(parent_start, parent_extent)
    val b = clip_end(child_start, child_extent)
    val finish = llint_earlier(a, b)
    val extent = llint_sub(finish, llint_of_int(max(parent_start, child_start)))
in
    if extent <= 0LL then 0 else int_of_llint(extent)
end

implement render_clip_intersection(parent, child) = let
    val x = max(parent.x, child.x)
    val y = max(parent.y, child.y)
    val width = clip_overlap(parent.x, parent.width, child.x, child.width)
    val height = clip_overlap(parent.y, parent.height, child.y, child.height)
in
    @{x = x, y = y, width = width, height = height}
end

implement viewport_box(width, height) = @{x = 0, y = 0, width = width, height = height}

implement clip_is(a, b) =
    a.x = b.x andalso a.y = b.y andalso a.width = b.width andalso a.height = b.height

fn channel(byte: uint):<> float =
    g0int2float_int_float(g0uint2int_uint_int(g0uint_land_uint(byte, 255u))) / 255.0f

implement color_red(c) = channel(g0uint_lsr_uint(c, 24))

implement color_green(c) = channel(g0uint_lsr_uint(c, 16))

implement color_blue(c) = channel(g0uint_lsr_uint(c, 8))

implement color_alpha(c) = channel(c)

implement shade_code(m) =
    case+ m of
    | ShadeNone() => ~1
    | ShadeSolid() => 0
    | ShadeAlpha() => 1
    | ShadeRgba() => 2
