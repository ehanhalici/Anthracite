#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/d3d11_c.sats"
staload "gfx_dx/gpu_state.sats"
staload "gfx_dx/dx_device.sats"
staload "gfx_dx/dx_textures.sats"

(* The list ends with last. *)
fun ended_with{n:nat} .<n>. (list: &Textures(n) >> Textures(n + 1), last: Textures(1)):<!wrt> void =
    case+ list of
    | ~TexturesEnd() => list := last
    | @TextureHeld(_, _, _, _, _, rest) => let
            val () = ended_with(rest, last)
        in
            fold@(list)
        end

implement texture_added(list, name, texture, source, w, h) =
    ended_with(list, TextureHeld(name, texture, source, w, h, TexturesEnd()))

fn bound_none(context: !Com(DkContext)):<!ref,!wrt> void = let
    var none: ptr(null) = the_null_ptr
in
    source_none(context, 0u, 1u, none)
end

fun bound{n:nat} .<n>. (context: !Com(DkContext), list: !Textures(n), name: uint):<!ref,!wrt> void =
    case+ list of
    | TexturesEnd() => bound_none(context)
    | @TextureHeld(has, _, source, _, _, rest) =>
        if has = name then let
            val () = ID3D11DeviceContext_PSSetShaderResources(context, 0u, 1u, source)
        in
            fold@(list)
        end else let
            val () = bound(context, rest, name)
        in
            fold@(list)
        end

implement texture_bind(context, list, name) = bound(context, list, name)

fun filled{n:nat} .<n>. (
    context: !Com(DkContext),
    list: !Textures(n),
    name: uint,
    from: !Com(DkTexture)
):<!ref,!wrt> void =
    case+ list of
    | TexturesEnd() => ()
    | TextureHeld(has, texture, _, _, _, rest) =>
        if has = name then
            ID3D11DeviceContext_CopyResource(context, texture, from)
        else
            filled(context, rest, name, from)

implement texture_filled(context, list, name, from) = filled(context, list, name, from)

(* The box of the part, first row and column and those behind the last ones. *)
fn part_box(part: TexelPart):<!wrt> Box = let
    var box: Box?
    val () = box.left := u_of(part.x)
    val () = box.top := u_of(part.y)
    val () = box.front := 0u
    val () = box.right := u_of(part.x + part.w)
    val () = box.bottom := u_of(part.y + part.h)
    val () = box.back := 1u
in
    box
end

fun written{n:nat} .<n>. (
    context: !Com(DkContext),
    list: !Textures(n),
    name: uint,
    part: TexelPart
):<!ref,!wrt> bool =
    case+ list of
    | TexturesEnd() => false
    | TextureHeld(has, texture, _, w, h, rest) =>
        if has <> name then
            written(context, rest, name, part)
        else if part.x + part.w <= w andalso part.y + part.h <= h then let
            var box = part_box(part)
            val () = texels_sent(context, texture, 0u, box, part.from, u_of(part.row), 0u)
        in
            true
        end else
            false

implement texture_written(context, list, name, part) = written(context, list, name, part)

fun freed{n:nat} .<n>. (
    list: &Textures(n) >> Textures(m),
    name: uint
):<!ref,!wrt> #[m:nat | m <= n] void =
    case+ list of
    | TexturesEnd() => ()
    | @TextureHeld(has, _, _, _, _, rest) =>
        if has = name then let
            prval () = fold@(list)
            val+ ~TextureHeld(_, texture, source, _, _, rest) = list
            val () = dx_release(source)
            val () = dx_release(texture)
        in
            list := rest
        end else let
            val () = freed(rest, name)
        in
            fold@(list)
        end

implement texture_freed(list, name) = freed(list, name)

fun dropped{n:nat} .<n>. (list: Textures(n)):<!ref,!wrt> void =
    case+ list of
    | ~TexturesEnd() => ()
    | ~TextureHeld(_, texture, source, _, _, rest) => let
            val () = dx_release(source)
            val () = dx_release(texture)
        in
            dropped(rest)
        end

implement textures_free(list) = dropped(list)
