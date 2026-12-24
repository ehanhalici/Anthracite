#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_gpu/gpu_dev.sats"
staload "gfx_dx/dx_numbers.sats"

fn f_of{n:int}(n: int(n)):<> float = anth_d2f(n_i2d(n))

implement frame_constants(w, h, to) = let
    val () = array_initize_elt<float>(to, i2sz(REGISTER_FLOATS), f_of(0))
    val () = to.[0] := f_of(w)
in
    to.[1] := f_of(h)
end

implement blur_constants(w, h, radius, to) = let
    val () = array_initize_elt<float>(to, i2sz(REGISTER_FLOATS), f_of(0))
    val () = to.[0] := f_of(radius) / f_of(w)
in
    to.[1] := f_of(radius) / f_of(h)
end

implement round_constants(shape, to) = let
    val line = shape.border_color
    val () = array_initize_elt<float>(to, i2sz(ROUND_FLOATS), f_of(0))
    val () = to.[0] := f_of(shape.w)
    val () = to.[1] := f_of(shape.h)
    val () = to.[2] := f_of(shape.border)
    val () = to.[3] := f_of(shape.softness)
    val () = to.[4] := f_of(shape.top_left)
    val () = to.[5] := f_of(shape.top_right)
    val () = to.[6] := f_of(shape.bottom_right)
    val () = to.[7] := f_of(shape.bottom_left)
    val () = to.[8] := color_red(line)
    val () = to.[9] := color_green(line)
    val () = to.[10] := color_blue(line)
in
    to.[11] := color_alpha(line)
end

implement ring_place(used, count) =
    if used + count <= RING_VERTICES then
        @{room = RingBehind(), at = used}
    else
        @{room = RingFresh(), at = 0}

implement clip_edges(clip) =
    @{left = clip.x, top = clip.y, right = clip.x + clip.width, bottom = clip.y + clip.height}
