(* The last frame of a window, kept for when it is asked for again (gfx_dx/dx_device.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/d3d11_c.sats"
staload "gfx_dx/dx_build.sats"
staload "gfx_dx/dx_device.sats"

implement dx_kept_free(kept) =
    case+ kept of
    | ~DxKeptNone() => ()
    | ~DxKeptFrame(texture, _, _) => dx_release(texture)

(* The buffer the next frame shown is taken from. *)
fn next_buffer(chain: !Com(DkChain)):<!ref,!wrt> [ok:bool] Maybe(DkTexture, ok) = let
    var face: Guid = IID_TEXTURE
    var it: Com(DkTexture)?
    val r = IDXGISwapChain1_GetBuffer(chain, 0u, face, it)
in
    if r >= 0 then let
        prval () = opt_unsome(it)
    in
        Some_vt(it)
    end else let
        prval () = opt_unnone(it)
    in
        None_vt()
    end
end

(* Room for a frame like the one in the buffer. *)
fn kept_make(device: !Com(DkDevice), like: TextureDesc):<1> DxKept = let
    var desc = like
    val () = desc.Usage := USAGE_DEFAULT
    val () = desc.BindFlags := BIND_SOURCE
    val () = desc.CPUAccessFlags := 0u
    val () = desc.MiscFlags := 0u
    var it: Com(DkTexture)?
    val r = texture_create(device, desc, the_null_ptr, it)
in
    case+ dx_made("CreateTexture2D", r, it) of
    | ~None_vt() => DxKeptNone()
    | ~Some_vt(texture) => DxKeptFrame(texture, like.Width, like.Height)
end

fn is_like(kept: !DxKept, like: TextureDesc):<> bool =
    case+ kept of
    | DxKeptNone() => false
    | DxKeptFrame(_, w, h) => w = like.Width andalso h = like.Height

fn desc_of(texture: !Com(DkTexture)):<!ref,!wrt> TextureDesc = let
    var desc: TextureDesc?
    val () = ID3D11Texture2D_GetDesc(texture, desc)
in
    desc
end

(* The one there is, when a frame of the buffer's size fits in it. *)
fn kept_fit(device: !Com(DkDevice), kept: DxKept, like: TextureDesc):<1> DxKept =
    if is_like(kept, like) then
        kept
    else let
        val () = dx_kept_free(kept)
    in
        kept_make(device, like)
    end

implement dx_frame_keep(device, context, chain, kept) =
    case+ next_buffer(chain) of
    | ~None_vt() => kept
    | ~Some_vt(buffer) => let
            val kept = kept_fit(device, kept, desc_of(buffer))
            val () =
                case+ kept of
                | DxKeptNone() => ()
                | DxKeptFrame(texture, _, _) =>
                    ID3D11DeviceContext_CopyResource(context, texture, buffer)
            val () = dx_release(buffer)
        in
            kept
        end

implement dx_frame_again(context, chain, kept) =
    case+ kept of
    | DxKeptNone() => false
    | DxKeptFrame(texture, _, _) => (
            case+ next_buffer(chain) of
            | ~None_vt() => false
            | ~Some_vt(buffer) => let
                    val fits = is_like(kept, desc_of(buffer))
                    val () =
                        if fits then
                            ID3D11DeviceContext_CopyResource(context, buffer, texture)
                        else
                            ()
                    val () = dx_release(buffer)
                in
                    fits
                end
        )

implement dx_lost_reason(device) = dx_reason(int_word(ID3D11Device_GetDeviceRemovedReason(device)))
