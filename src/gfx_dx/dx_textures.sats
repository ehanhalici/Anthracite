(* The textures of the device, each under the number its name holds (gfx_dx/gpu_state.sats). A name outlives its texture:
   one that is not in the list any more finds nothing, and no call of Direct3D is made for it. *)
staload "foundation/pixel.sats"
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/gpu_state.sats"

(* Behind the others. *)
fun texture_added(
    list: &Textures >> _,
    name: uint,
    texture: Com(DkTexture),
    source: Com(DkSource),
    w: PxPos,
    h: PxPos
):<!wrt> void
(* The programs sample the texture from now on, or none when it is not there. *)
fun texture_bind(context: !Com(DkContext), list: !Textures, name: uint):<!ref,!wrt> void
(* All of its texels become those of from, which has the same size and format. *)
fun texture_filled(
    context: !Com(DkContext),
    list: !Textures,
    name: uint,
    from: !Com(DkTexture)
):<!ref,!wrt> void
fun texture_freed(list: &Textures >> _, name: uint):<!ref,!wrt> void
fun textures_free(list: Textures):<!ref,!wrt> void

(* A rectangle of a texture, and the bytes for it: their rows are row bytes apart. *)
typedef TexelPart = @{
    x = PxNat,
    y = PxNat,
    w = PxPos,
    h = PxPos,
    from = ptr,
    row = PxPos
}

(* False when the part does not lie inside the texture; nothing is written then. *)
fun texture_written(
    context: !Com(DkContext),
    list: !Textures,
    name: uint,
    part: TexelPart
):<!ref,!wrt> bool
