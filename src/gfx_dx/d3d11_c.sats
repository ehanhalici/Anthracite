%{#
#include <windows.h>
#include <d3d11.h>
#include <dxgi1_2.h>
#include <d3dcompiler.h>
#include <string.h>
%}

(* The calls of Direct3D 11 and of its compiler: this directory's only face to them (the calls that make and show a swap
   chain are in surf_dx_win32/dxgi_c.sats). A call of an object is a C function of the header by the name of the kind and
   the call, its first parameter the object.

   What is trusted of Direct3D, as its documentation says it: a call that makes an object leaves one reference when its
   answer is 0 or more and none otherwise; the memory of a ring that is open is the whole of it. *)
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/dx_numbers.sats"

(* On or off, 1 or 0. *)
typedef DxSwitch = natLt(2)

(* An object is made: given to the caller when the answer is no failure. *)
stadef MADE(r:int):bool = r >= 0

(* One reference less; what is left is of no use here. *)
fun com_release{k:DxKind}(it: Com(k)):<!ref,!wrt> uint = "mac#IUnknown_Release"

(* What tells the calls that ask for another face of an object which one. *)
typedef Guid = $extype_struct "IID" of {
    Data1 = uint
}

macdef IID_DEVICE = $extval(Guid, "IID_ID3D11Device")
macdef IID_CHAIN = $extval(Guid, "IID_IDXGISwapChain1")
macdef IID_TEXTURE = $extval(Guid, "IID_ID3D11Texture2D")

(* ---- The device ---- *)

macdef DRIVER_HARDWARE = $extval(uint, "D3D_DRIVER_TYPE_HARDWARE")
macdef DRIVER_WARP = $extval(uint, "D3D_DRIVER_TYPE_WARP")
macdef LEVEL_11_0 = $extval(uint, "D3D_FEATURE_LEVEL_11_0")
macdef LEVEL_10_1 = $extval(uint, "D3D_FEATURE_LEVEL_10_1")
macdef LEVEL_10_0 = $extval(uint, "D3D_FEATURE_LEVEL_10_0")
macdef SINGLE_THREADED = $extval(uint, "D3D11_CREATE_DEVICE_SINGLETHREADED")
macdef SDK_VERSION = $extval(uint, "D3D11_SDK_VERSION")

(* The first of the n levels the driver has. *)
fun D3D11CreateDevice{n:pos}(
    adapter: ptr(null),
    driver: uint,
    software: ptr(null),
    flags: uint,
    levels: &(@[uint][n]),
    n: uint(n),
    sdk: uint,
    device: &Com(DkDevice)? >> opt(Com(DkDevice), MADE(r)),
    level: ptr(null),
    context: &Com(DkContext)? >> opt(Com(DkContext), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"
(* Another reference to the same object. *)
fun device_again(
    it: !Com(DkDevice),
    face: &Guid,
    to: &Com(DkDevice)? >> opt(Com(DkDevice), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#IUnknown_QueryInterface"
fun chain_again(
    it: !Com(DkChain),
    face: &Guid,
    to: &Com(DkChain)? >> opt(Com(DkChain), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#IUnknown_QueryInterface"
(* A reference to the one context the device has. *)
fun ID3D11Device_GetImmediateContext(
    device: !Com(DkDevice),
    to: &Com(DkContext)? >> Com(DkContext)
):<!ref,!wrt> void = "mac#"
(* Why the device is gone; 0 while it is there. *)
fun ID3D11Device_GetDeviceRemovedReason(device: !Com(DkDevice)):<!ref,!wrt> int = "mac#"

(* ---- Programs ---- *)

macdef COMPILE_STRICT = $extval(uint, "D3DCOMPILE_ENABLE_STRICTNESS")

(* What the compiler has to say of a text, at e. *)
absview SaidHeld(e:addr)

fun D3DCompile{n:nat}(
    held: !unit_v >> option_v(SaidHeld(e), e > null) | source: string(n),
    n: size_t(n),
    name: ptr(null),
    macros: ptr(null),
    includes: ptr(null),
    start: string,
    target: string,
    flags: uint,
    effects: uint,
    code: &Com(DkCode)? >> opt(Com(DkCode), MADE(r)),
    said: &ptr? >> ptr(e)
):<!ref,!wrt> #[r:int; e:agez] int(r) = "mac#"
(* Its text, which ends with a 0. *)
fun said_text{e:agz}(
    held: !SaidHeld(e) | said: ptr(e)
):<!ref> string = "mac#ID3D10Blob_GetBufferPointer"
fun said_release{e:agz}(
    held: SaidHeld(e) | said: ptr(e)
):<!ref,!wrt> uint = "mac#ID3D10Blob_Release"
fun ID3D10Blob_GetBufferPointer(code: !Com(DkCode)):<!ref> ptr = "mac#"
fun ID3D10Blob_GetBufferSize(code: !Com(DkCode)):<!ref> size_t = "mac#"

fun ID3D11Device_CreateVertexShader(
    device: !Com(DkDevice),
    code: ptr,
    size: size_t,
    linkage: ptr(null),
    to: &Com(DkVertexProgram)? >> opt(Com(DkVertexProgram), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"
fun ID3D11Device_CreatePixelShader(
    device: !Com(DkDevice),
    code: ptr,
    size: size_t,
    linkage: ptr(null),
    to: &Com(DkPixelProgram)? >> opt(Com(DkPixelProgram), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"

(* One part of a vertex, and the name the vertex program calls it by. *)
typedef VertexPart = $extype_struct "D3D11_INPUT_ELEMENT_DESC" of {
    SemanticName = string,
    SemanticIndex = uint,
    Format = uint,
    InputSlot = uint,
    AlignedByteOffset = uint,
    InputSlotClass = uint,
    InstanceDataStepRate = uint
}

macdef TWO_FLOATS = $extval(uint, "DXGI_FORMAT_R32G32_FLOAT")
macdef FOUR_FLOATS = $extval(uint, "DXGI_FORMAT_R32G32B32A32_FLOAT")
macdef PER_VERTEX = $extval(uint, "D3D11_INPUT_PER_VERTEX_DATA")

fun ID3D11Device_CreateInputLayout{n:pos}(
    device: !Com(DkDevice),
    parts: &(@[VertexPart][n]),
    n: uint(n),
    code: ptr,
    size: size_t,
    to: &Com(DkVertexLayout)? >> opt(Com(DkVertexLayout), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"

(* ---- How a program's colours get into the frame ---- *)

typedef TargetBlend = $extype_struct "D3D11_RENDER_TARGET_BLEND_DESC" of {
    BlendEnable = DxSwitch,
    SrcBlend = uint,
    DestBlend = uint,
    BlendOp = uint,
    SrcBlendAlpha = uint,
    DestBlendAlpha = uint,
    BlendOpAlpha = uint,
    RenderTargetWriteMask = uchar
}

typedef BlendDesc = $extype_struct "D3D11_BLEND_DESC" of {
    AlphaToCoverageEnable = DxSwitch,
    IndependentBlendEnable = DxSwitch,
    RenderTarget = @[TargetBlend][8]
}

macdef BLEND_SRC_ALPHA = $extval(uint, "D3D11_BLEND_SRC_ALPHA")
macdef BLEND_INV_SRC_ALPHA = $extval(uint, "D3D11_BLEND_INV_SRC_ALPHA")
macdef BLEND_OP_ADD = $extval(uint, "D3D11_BLEND_OP_ADD")
macdef WRITE_ALL = $extval(uchar, "D3D11_COLOR_WRITE_ENABLE_ALL")

fun ID3D11Device_CreateBlendState(
    device: !Com(DkDevice),
    desc: &BlendDesc,
    to: &Com(DkBlend)? >> opt(Com(DkBlend), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"

typedef SamplerDesc = $extype_struct "D3D11_SAMPLER_DESC" of {
    Filter = uint,
    AddressU = uint,
    AddressV = uint,
    AddressW = uint,
    MipLODBias = float,
    MaxAnisotropy = uint,
    ComparisonFunc = uint,
    BorderColor = @[float][4],
    MinLOD = float,
    MaxLOD = float
}

macdef FILTER_LINEAR = $extval(uint, "D3D11_FILTER_MIN_MAG_MIP_LINEAR")
macdef ADDRESS_CLAMP = $extval(uint, "D3D11_TEXTURE_ADDRESS_CLAMP")
macdef COMPARISON_NEVER = $extval(uint, "D3D11_COMPARISON_NEVER")

fun ID3D11Device_CreateSamplerState(
    device: !Com(DkDevice),
    desc: &SamplerDesc,
    to: &Com(DkSampler)? >> opt(Com(DkSampler), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"

typedef RasterDesc = $extype_struct "D3D11_RASTERIZER_DESC" of {
    FillMode = uint,
    CullMode = uint,
    FrontCounterClockwise = DxSwitch,
    DepthBias = intGte(0),
    DepthBiasClamp = float,
    SlopeScaledDepthBias = float,
    DepthClipEnable = DxSwitch,
    ScissorEnable = DxSwitch,
    MultisampleEnable = DxSwitch,
    AntialiasedLineEnable = DxSwitch
}

macdef FILL_SOLID = $extval(uint, "D3D11_FILL_SOLID")
macdef CULL_NONE = $extval(uint, "D3D11_CULL_NONE")

fun ID3D11Device_CreateRasterizerState(
    device: !Com(DkDevice),
    desc: &RasterDesc,
    to: &Com(DkRaster)? >> opt(Com(DkRaster), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"

(* ---- Buffers ---- *)

typedef BufferDesc(b:int) = $extype_struct "D3D11_BUFFER_DESC" of {
    ByteWidth = uint(b),
    Usage = uint,
    BindFlags = uint,
    CPUAccessFlags = uint,
    MiscFlags = uint,
    StructureByteStride = uint
}

macdef USAGE_DEFAULT = $extval(uint, "D3D11_USAGE_DEFAULT")
macdef USAGE_DYNAMIC = $extval(uint, "D3D11_USAGE_DYNAMIC")
macdef BIND_VERTICES = $extval(uint, "D3D11_BIND_VERTEX_BUFFER")
macdef BIND_CONSTANTS = $extval(uint, "D3D11_BIND_CONSTANT_BUFFER")
macdef BIND_SOURCE = $extval(uint, "D3D11_BIND_SHADER_RESOURCE")
macdef WRITTEN_BY_PROCESSOR = $extval(uint, "D3D11_CPU_ACCESS_WRITE")

fun ring_create(
    device: !Com(DkDevice),
    desc: &BufferDesc(RING_BYTES),
    first: ptr(null),
    to: &Com(DkRing)? >> opt(Com(DkRing), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#ID3D11Device_CreateBuffer"
fun constants_create{n:pos}(
    device: !Com(DkDevice),
    desc: &BufferDesc(4 * n),
    first: ptr(null),
    to: &Com(DkConstants(n))? >> opt(Com(DkConstants(n)), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#ID3D11Device_CreateBuffer"

(* The memory of the ring at l, open to be written and not to be read. *)
absview RingOpen(l:addr)

typedef Mapped(l:addr) = $extype_struct "D3D11_MAPPED_SUBRESOURCE" of {
    pData = ptr(l)
}

macdef MAP_FRESH = $extval(uint, "D3D11_MAP_WRITE_DISCARD")
macdef MAP_BEHIND = $extval(uint, "D3D11_MAP_WRITE_NO_OVERWRITE")

fun ring_open(
    open_pf: !unit_v >> option_v(RingOpen(l), MADE(r)) | context: !Com(DkContext),
    ring: !Com(DkRing),
    part: uint(0),
    how: uint,
    flags: uint(0),
    to: &Mapped(null)? >> opt(Mapped(l), MADE(r))
):<!ref,!wrt> #[l:addr; r:int] int(r) = "mac#ID3D11DeviceContext_Map"
(* The first bytes at from become those of the vertices from number at on. *)
fun vertices_written{l:addr}{at,n:nat | at + n <= RING_VERTICES}(
    room: !RingOpen(l) | to: ptr(l + (VERTEX_BYTES * at) * sizeof(byte)),
    from: ptr,
    bytes: size_t(VERTEX_BYTES * n)
):<!wrt> ptr = "mac#memcpy"
fun ring_close{l:addr}(
    room: RingOpen(l) | context: !Com(DkContext),
    ring: !Com(DkRing),
    part: uint(0)
):<!ref,!wrt> void = "mac#ID3D11DeviceContext_Unmap"

(* All of a buffer of constants at once. *)
fun constants_sent{n:pos}(
    context: !Com(DkContext),
    to: !Com(DkConstants(n)),
    part: uint(0),
    box: ptr(null),
    from: &(@[float][n]),
    row: uint(0),
    depth: uint(0)
):<!ref,!wrt> void = "mac#ID3D11DeviceContext_UpdateSubresource"
fun numbers_sent{n:pos}(
    context: !Com(DkContext),
    to: !Com(DkConstants(n)),
    part: uint(0),
    box: ptr(null),
    from: &(@[intGte(~1)][n]),
    row: uint(0),
    depth: uint(0)
):<!ref,!wrt> void = "mac#ID3D11DeviceContext_UpdateSubresource"

(* ---- Textures ---- *)

typedef Samples = $extype_struct "struct DXGI_SAMPLE_DESC" of {
    Count = uint,
    Quality = uint
}

typedef TextureDesc = $extype_struct "D3D11_TEXTURE2D_DESC" of {
    Width = uint,
    Height = uint,
    MipLevels = uint,
    ArraySize = uint,
    Format = uint,
    SampleDesc = Samples,
    Usage = uint,
    BindFlags = uint,
    CPUAccessFlags = uint,
    MiscFlags = uint
}

typedef Texels = $extype_struct "D3D11_SUBRESOURCE_DATA" of {
    pSysMem = ptr,
    SysMemPitch = uint,
    SysMemSlicePitch = uint
}

macdef ONE_BYTE = $extval(uint, "DXGI_FORMAT_R8_UNORM")
macdef RGBA_BYTES = $extval(uint, "DXGI_FORMAT_R8G8B8A8_UNORM")
macdef BGRA_BYTES = $extval(uint, "DXGI_FORMAT_B8G8R8A8_UNORM")

(* A texture whose texels are not set. *)
fun texture_create(
    device: !Com(DkDevice),
    desc: &TextureDesc,
    first: ptr(null),
    to: &Com(DkTexture)? >> opt(Com(DkTexture), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#ID3D11Device_CreateTexture2D"
fun texture_create_of(
    device: !Com(DkDevice),
    desc: &TextureDesc,
    first: &Texels,
    to: &Com(DkTexture)? >> opt(Com(DkTexture), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#ID3D11Device_CreateTexture2D"
fun ID3D11Texture2D_GetDesc(
    texture: !Com(DkTexture),
    to: &TextureDesc? >> _
):<!ref,!wrt> void = "mac#"
fun ID3D11Device_CreateShaderResourceView(
    device: !Com(DkDevice),
    texture: !Com(DkTexture),
    desc: ptr(null),
    to: &Com(DkSource)? >> opt(Com(DkSource), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"
fun ID3D11Device_CreateRenderTargetView(
    device: !Com(DkDevice),
    texture: !Com(DkTexture),
    desc: ptr(null),
    to: &Com(DkTarget)? >> opt(Com(DkTarget), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"

(* Columns left .. right and rows top .. bottom, without the last ones. *)
typedef Box = $extype_struct "D3D11_BOX" of {
    left = uint,
    top = uint,
    front = uint,
    right = uint,
    bottom = uint,
    back = uint
}

(* The box, which lies inside the texture, from the bytes at from on, whose rows are row bytes apart. *)
fun texels_sent(
    context: !Com(DkContext),
    to: !Com(DkTexture),
    part: uint(0),
    box: &Box,
    from: ptr,
    row: uint,
    depth: uint(0)
):<!ref,!wrt> void = "mac#ID3D11DeviceContext_UpdateSubresource"
(* All of a texture, into one of the same size and format. *)
fun ID3D11DeviceContext_CopyResource(
    context: !Com(DkContext),
    to: !Com(DkTexture),
    from: !Com(DkTexture)
):<!ref,!wrt> void = "mac#"

(* ---- What the context draws with: it stays as it is set until it is set again ---- *)

macdef TRIANGLES = $extval(uint, "D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST")

fun ID3D11DeviceContext_IASetPrimitiveTopology(
    context: !Com(DkContext),
    how: uint
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_IASetInputLayout(
    context: !Com(DkContext),
    layout: !Com(DkVertexLayout)
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_IASetVertexBuffers(
    context: !Com(DkContext),
    first: uint(0),
    n: uint(1),
    ring: &Com(DkRing),
    stride: &uint,
    offset: &uint
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_VSSetShader(
    context: !Com(DkContext),
    program: !Com(DkVertexProgram),
    instances: ptr(null),
    n: uint(0)
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_VSSetConstantBuffers{n:int}(
    context: !Com(DkContext),
    place: uint,
    one: uint(1),
    constants: &Com(DkConstants(n))
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_PSSetShader(
    context: !Com(DkContext),
    program: !Com(DkPixelProgram),
    instances: ptr(null),
    n: uint(0)
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_PSSetConstantBuffers{n:int}(
    context: !Com(DkContext),
    place: uint,
    one: uint(1),
    constants: &Com(DkConstants(n))
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_PSSetSamplers(
    context: !Com(DkContext),
    place: uint(0),
    one: uint(1),
    sampler: &Com(DkSampler)
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_PSSetShaderResources(
    context: !Com(DkContext),
    place: uint(0),
    one: uint(1),
    source: &Com(DkSource)
):<!ref,!wrt> void = "mac#"
(* No texture: a program that samples one reads 0. *)
fun source_none(
    context: !Com(DkContext),
    place: uint(0),
    one: uint(1),
    none: &ptr(null)
):<!ref,!wrt> void = "mac#ID3D11DeviceContext_PSSetShaderResources"
fun ID3D11DeviceContext_OMSetBlendState(
    context: !Com(DkContext),
    blend: !Com(DkBlend),
    factor: ptr(null),
    samples: uint
):<!ref,!wrt> void = "mac#"
fun ID3D11DeviceContext_OMSetRenderTargets(
    context: !Com(DkContext),
    one: uint(1),
    target: &Com(DkTarget),
    depth: ptr(null)
):<!ref,!wrt> void = "mac#"
fun target_none(
    context: !Com(DkContext),
    none: uint(0),
    targets: ptr(null),
    depth: ptr(null)
):<!ref,!wrt> void = "mac#ID3D11DeviceContext_OMSetRenderTargets"
fun ID3D11DeviceContext_RSSetState(
    context: !Com(DkContext),
    raster: !Com(DkRaster)
):<!ref,!wrt> void = "mac#"

typedef Viewport = $extype_struct "D3D11_VIEWPORT" of {
    TopLeftX = float,
    TopLeftY = float,
    Width = float,
    Height = float,
    MinDepth = float,
    MaxDepth = float
}

fun ID3D11DeviceContext_RSSetViewports(
    context: !Com(DkContext),
    one: uint(1),
    port: &Viewport
):<!ref,!wrt> void = "mac#"

typedef ClipRect = $extype_struct "D3D11_RECT" of {
    left = ClipEdge,
    top = ClipEdge,
    right = ClipEdge,
    bottom = ClipEdge
}

fun ID3D11DeviceContext_RSSetScissorRects(
    context: !Com(DkContext),
    one: uint(1),
    rect: &ClipRect
):<!ref,!wrt> void = "mac#"

(* ---- Drawing ---- *)

fun ID3D11DeviceContext_ClearRenderTargetView(
    context: !Com(DkContext),
    target: !Com(DkTarget),
    color: &(@[float][4])
):<!ref,!wrt> void = "mac#"
(* n vertices from number at on: vertices_written has set them. *)
fun ID3D11DeviceContext_Draw{at,n:nat | at + n <= RING_VERTICES}(
    context: !Com(DkContext),
    n: uint(n),
    at: uint(at)
):<!ref,!wrt> void = "mac#"

(* ---- The buffer of a window the next frame is drawn in ---- *)

fun IDXGISwapChain1_GetBuffer(
    chain: !Com(DkChain),
    number: uint(0),
    face: &Guid,
    to: &Com(DkTexture)? >> opt(Com(DkTexture), MADE(r))
):<!ref,!wrt> #[r:int] int(r) = "mac#"
(* The number of buffers and their format stay. No reference to one may be left. *)
fun IDXGISwapChain1_ResizeBuffers(
    chain: !Com(DkChain),
    count: uint(0),
    w: uint,
    h: uint,
    format: uint,
    flags: uint(0)
):<!ref,!wrt> #[r:int] int(r) = "mac#"

macdef SAME_FORMAT = $extval(uint, "DXGI_FORMAT_UNKNOWN")
