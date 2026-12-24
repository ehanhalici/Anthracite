%{#
#include <windows.h>
#include <d3d11.h>
#include <dxgi1_3.h>
%}

(* The calls of DXGI that put a swap chain into a window and show its frames: surf_dx_win32.dats alone imports this face.
   What a call that makes an object leaves is as in gfx_dx/d3d11_c.sats. *)
staload "foundation/pixel.sats"
staload "gfx_dx/dx_device.sats"

(* What tells a call that asks for another face of an object which one. *)
typedef FaceName = $extype_struct "IID" of {
    Data1 = uint
}

macdef IID_DXGI_DEVICE = $extval(FaceName, "IID_IDXGIDevice")
macdef IID_FACTORY = $extval(FaceName, "IID_IDXGIFactory2")

(* From the device to what makes swap chains for it. *)
fun ID3D11Device_QueryInterface(
    device: !DxDevice,
    face: &FaceName,
    to: &DxDxgiDevice? >> opt(DxDxgiDevice, r >= 0)
):<!ref,!wrt> #[r:int] int(r) = "mac#"
fun IDXGIDevice_GetAdapter(
    device: !DxDxgiDevice,
    to: &DxAdapter? >> opt(DxAdapter, r >= 0)
):<!ref,!wrt> #[r:int] int(r) = "mac#"
fun IDXGIAdapter_GetParent(
    adapter: !DxAdapter,
    face: &FaceName,
    to: &DxFactory? >> opt(DxFactory, r >= 0)
):<!ref,!wrt> #[r:int] int(r) = "mac#"

typedef ChainSamples = $extype_struct "struct DXGI_SAMPLE_DESC" of {
    Count = uint,
    Quality = uint
}

typedef ChainDesc = $extype_struct "DXGI_SWAP_CHAIN_DESC1" of {
    Width = uint,
    Height = uint,
    Format = uint,
    Stereo = natLt(2),
    SampleDesc = ChainSamples,
    BufferUsage = uint,
    BufferCount = uint,
    Scaling = uint,
    SwapEffect = uint,
    AlphaMode = uint,
    Flags = uint
}

macdef CHAIN_FORMAT = $extval(uint, "DXGI_FORMAT_B8G8R8A8_UNORM")
macdef CHAIN_DRAWN_IN = $extval(uint, "DXGI_USAGE_RENDER_TARGET_OUTPUT")
macdef CHAIN_STRETCHED = $extval(uint, "DXGI_SCALING_STRETCH")
macdef CHAIN_FLIPPED = $extval(uint, "DXGI_SWAP_EFFECT_FLIP_DISCARD")
macdef CHAIN_OPAQUE = $extval(uint, "DXGI_ALPHA_MODE_IGNORE")

(* window: an HWND no other chain is in. *)
fun IDXGIFactory2_CreateSwapChainForHwnd(
    factory: !DxFactory,
    device: !DxDevice,
    window: ptr,
    desc: &ChainDesc,
    fullscreen: ptr(null),
    output: ptr(null),
    to: &DxChain? >> opt(DxChain, r >= 0)
):<!ref,!wrt> #[r:int] int(r) = "mac#"

macdef NO_ALT_ENTER = $extval(uint, "DXGI_MWA_NO_ALT_ENTER")

fun IDXGIFactory2_MakeWindowAssociation(
    factory: !DxFactory,
    window: ptr,
    flags: uint
):<!ref,!wrt> int = "mac#"

(* Shows the frame of the chain's next buffer. interval: how many times the screen is drawn before this returns, when
   there are frames enough waiting. *)
fun IDXGISwapChain1_Present(chain: !DxChain, interval: uint, flags: uint):<!ref,!wrt> int = "mac#"
