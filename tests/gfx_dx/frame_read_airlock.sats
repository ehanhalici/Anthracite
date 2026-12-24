(* How a test gets the pixels of a frame back from the card (support/frame_pixels_dx.dats); never linked into the app. *)
staload "gfx_dx/dx_object.sats"

%{#
#include <windows.h>
#include <string.h>
#include <d3d11.h>
%}

(* A texture that is only copied into and read by the processor. *)
macdef USAGE_STAGING = $extval(uint, "D3D11_USAGE_STAGING")
macdef READ_BY_PROCESSOR = $extval(uint, "D3D11_CPU_ACCESS_READ")
macdef MAP_READ = $extval(uint, "D3D11_MAP_READ")

(* Where the texels lie while the texture is open; its rows are RowPitch bytes apart. *)
typedef PictureOpen = $extype_struct "D3D11_MAPPED_SUBRESOURCE" of {
    pData = ptr,
    RowPitch = uint
}

(* Waits until the card has drawn all it was told to. *)
fun picture_open(
    context: !Com(DkContext),
    picture: !Com(DkTexture),
    part: uint(0),
    how: uint,
    flags: uint(0),
    to: &PictureOpen? >> opt(PictureOpen, r >= 0)
): #[r:int] int(r) = "mac#ID3D11DeviceContext_Map"
fun picture_close(
    context: !Com(DkContext),
    picture: !Com(DkTexture),
    part: uint(0)
): void = "mac#ID3D11DeviceContext_Unmap"
fun row_copied(to: ptr, from: ptr, bytes: size_t): ptr = "mac#memcpy"
