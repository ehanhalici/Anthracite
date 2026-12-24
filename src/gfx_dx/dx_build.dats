#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "gfx_gpu/vertex_layout.hats"

staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/dx_numbers.sats"
staload "gfx_dx/hlsl_sources.sats"
staload "gfx_dx/d3d11_c.sats"
staload "gfx_dx/gpu_state.sats"
staload "gfx_dx/dx_device.sats"
staload "gfx_dx/dx_build.sats"

implement dx_call_failed(call, r) =
    case+ dx_answer(r) of
    | DxDone() => ()
    | DxOccluded() => ()
    | DxLost() => ()
    | DxFailed() =>
        println!("event=dx_call status=failed call=", call, " reason=", dx_reason(r), " answer=", r)

implement dx_release(it) = let
    (* how many references are left, which others hold *)
    val _ = com_release(it)
in
end

(* ---- An object that may not have been made ---- *)

implement dx_made(call, r, it) =
    if r >= 0 then let
        prval () = opt_unsome(it)
    in
        Some_vt(it)
    end else let
        prval () = opt_unnone(it)
        val () = dx_call_failed(call, r)
    in
        None_vt()
    end

implement is_there(it) =
    case+ it of
    | Some_vt(_) => true
    | None_vt() => false

implement maybe_free(it) =
    case+ it of
    | ~Some_vt(it) => dx_release(it)
    | ~None_vt() => ()

implement both(a, b) = if a then b else false

(* ---- Programs ---- *)

(* What the compiler has to say of a text it refuses. *)
fn said_logged(said: string):<1> void = let
    var line = buf_make(256)
    val () = buf_push_cstr(line, "event=shader_compile status=failed log=\"")
    val () = buf_push_cstr(line, said)
    val () = buf_push_cstr(line, "\"\n")
    val () = buf_terminate(line)
    val () = prerr_string(buf_cstr(line))
in
    buf_free(line)
end

fn said_dropped{e:agz}(held: SaidHeld(e) | said: ptr(e)):<!ref,!wrt> void = let
    (* nobody else holds it *)
    val _ = said_release(held | said)
in
end

(* The text's start is its function main. *)
fn code_make{n:nat}(source: string(n), target: string):<1> [ok:bool] Maybe(DkCode, ok) = let
    var code: Com(DkCode)?
    var said: ptr?
    prval held = unit_v()
    val r = D3DCompile(
        held | source,
        string1_length(source),
        the_null_ptr,
        the_null_ptr,
        the_null_ptr,
        "main",
        target,
        COMPILE_STRICT,
        0u,
        code,
        said
    )
in
    if ptr_is_null(said) then let
        prval None_v() = held
    in
        dx_made("D3DCompile", r, code)
    end else let
        prval Some_v(held) = held
        val () =
            if r >= 0 then
                ()
            else
                said_logged(said_text(held | said))
        val () = said_dropped(held | said)
    in
        dx_made("D3DCompile", r, code)
    end
end

fn vertex_program_make(
    device: !Com(DkDevice),
    code: !Com(DkCode)
):<1> [ok:bool] Maybe(DkVertexProgram, ok) = let
    var it: Com(DkVertexProgram)?
    val r = ID3D11Device_CreateVertexShader(
        device,
        ID3D10Blob_GetBufferPointer(code),
        ID3D10Blob_GetBufferSize(code),
        the_null_ptr,
        it
    )
in
    dx_made("CreateVertexShader", r, it)
end

fn vertex_part(name: string, format: uint, offset: uint):<!wrt> VertexPart = let
    var part: VertexPart?
    val () = part.SemanticName := name
    val () = part.SemanticIndex := 0u
    val () = part.Format := format
    val () = part.InputSlot := 0u
    val () = part.AlignedByteOffset := offset
    val () = part.InputSlotClass := PER_VERTEX
    val () = part.InstanceDataStepRate := 0u
in
    part
end

(* gfx_gpu/vertex_layout.hats, by the names the vertex program has for its parts. *)
fn vertex_layout_make(
    device: !Com(DkDevice),
    code: !Com(DkCode)
):<1> [ok:bool] Maybe(DkVertexLayout, ok) = let
    var parts = @[VertexPart][3] (
        vertex_part("POSITION", TWO_FLOATS, u_of(RENDER_POSITION_OFFSET_BYTES)),
        vertex_part("COLOR", FOUR_FLOATS, u_of(RENDER_COLOR_OFFSET_BYTES)),
        vertex_part("TEXCOORD", TWO_FLOATS, u_of(RENDER_TEXTURE_OFFSET_BYTES))
    )
    var it: Com(DkVertexLayout)?
    val r = ID3D11Device_CreateInputLayout(
        device,
        parts,
        3u,
        ID3D10Blob_GetBufferPointer(code),
        ID3D10Blob_GetBufferSize(code),
        it
    )
in
    dx_made("CreateInputLayout", r, it)
end

fn pixel_program_make{n:nat}(
    device: !Com(DkDevice),
    source: string(n)
):<1> [ok:bool] Maybe(DkPixelProgram, ok) =
    case+ code_make(source, "ps_4_0") of
    | ~None_vt() => None_vt()
    | ~Some_vt(code) => let
            var it: Com(DkPixelProgram)?
            val r = ID3D11Device_CreatePixelShader(
                device,
                ID3D10Blob_GetBufferPointer(code),
                ID3D10Blob_GetBufferSize(code),
                the_null_ptr,
                it
            )
            val () = dx_release(code)
        in
            dx_made("CreatePixelShader", r, it)
        end

(* The vertex program and the layout of what it reads, both out of its code. *)
vtypedef VertexSide(a:bool,b:bool) = @{
    program = Maybe(DkVertexProgram, a),
    layout = Maybe(DkVertexLayout, b)
}

fn vertex_side_make(device: !Com(DkDevice)):<1> [a,b:bool] VertexSide(a, b) =
    case+ code_make(VERTEX_SOURCE, "vs_4_0") of
    | ~None_vt() => @{program = None_vt(), layout = None_vt()}
    | ~Some_vt(code) => let
            val program = vertex_program_make(device, code)
            val layout = vertex_layout_make(device, code)
            val () = dx_release(code)
        in
            @{program = program, layout = layout}
        end

implement programs_build(device) = let
    val @{program = vertex, layout = layout} = vertex_side_make(device)
    val quad = pixel_program_make(device, QUAD_SOURCE)
    val blur = pixel_program_make(device, BLUR_SOURCE)
    val round = pixel_program_make(device, ROUND_SOURCE)
in
    if both(
        is_there(vertex),
        both(is_there(layout), both(is_there(quad), both(is_there(blur), is_there(round))))
    )
    then let
        val+ ~Some_vt(a) = vertex
        val+ ~Some_vt(b) = layout
        val+ ~Some_vt(c) = quad
        val+ ~Some_vt(d) = blur
        val+ ~Some_vt(e) = round
    in
        ProgramsReady(@{vertex = a, layout = b, quad = c, blur = d, round = e})
    end else let
        val () = maybe_free(vertex)
        val () = maybe_free(layout)
        val () = maybe_free(quad)
        val () = maybe_free(blur)
        val () = maybe_free(round)
    in
        ProgramsRefused()
    end
end

implement programs_free(programs) = let
    val @{vertex = vertex, layout = layout, quad = quad, blur = blur, round = round} = programs
    val () = dx_release(vertex)
    val () = dx_release(layout)
    val () = dx_release(quad)
    val () = dx_release(blur)
in
    dx_release(round)
end

(* ---- States ---- *)

(* What is drawn goes over what is there by its alpha, the alpha of the frame with it. *)
fn blend_make(device: !Com(DkDevice)):<1> [ok:bool] Maybe(DkBlend, ok) = let
    var target: TargetBlend?
    val () = target.BlendEnable := 1
    val () = target.SrcBlend := BLEND_SRC_ALPHA
    val () = target.DestBlend := BLEND_INV_SRC_ALPHA
    val () = target.BlendOp := BLEND_OP_ADD
    val () = target.SrcBlendAlpha := BLEND_SRC_ALPHA
    val () = target.DestBlendAlpha := BLEND_INV_SRC_ALPHA
    val () = target.BlendOpAlpha := BLEND_OP_ADD
    val () = target.RenderTargetWriteMask := WRITE_ALL
    var desc: BlendDesc?
    val () = desc.AlphaToCoverageEnable := 0
    val () = desc.IndependentBlendEnable := 0
    val () = array_initize_elt<TargetBlend>(desc.RenderTarget, i2sz(8), target)
    var it: Com(DkBlend)?
    val r = ID3D11Device_CreateBlendState(device, desc, it)
in
    dx_made("CreateBlendState", r, it)
end

(* Sampled between texels and held at the edges. *)
fn sampler_make(device: !Com(DkDevice)):<1> [ok:bool] Maybe(DkSampler, ok) = let
    var desc: SamplerDesc?
    val () = desc.Filter := FILTER_LINEAR
    val () = desc.AddressU := ADDRESS_CLAMP
    val () = desc.AddressV := ADDRESS_CLAMP
    val () = desc.AddressW := ADDRESS_CLAMP
    val () = desc.MipLODBias := 0.0f
    val () = desc.MaxAnisotropy := 1u
    val () = desc.ComparisonFunc := COMPARISON_NEVER
    val () = array_initize_elt<float>(desc.BorderColor, i2sz(4), 0.0f)
    val () = desc.MinLOD := 0.0f
    val () = desc.MaxLOD := 0.0f
    var it: Com(DkSampler)?
    val r = ID3D11Device_CreateSamplerState(device, desc, it)
in
    dx_made("CreateSamplerState", r, it)
end

(* A quad is drawn whichever way round its corners go, and only inside the clip. *)
fn raster_make(device: !Com(DkDevice)):<1> [ok:bool] Maybe(DkRaster, ok) = let
    var desc: RasterDesc?
    val () = desc.FillMode := FILL_SOLID
    val () = desc.CullMode := CULL_NONE
    val () = desc.FrontCounterClockwise := 0
    val () = desc.DepthBias := 0
    val () = desc.DepthBiasClamp := 0.0f
    val () = desc.SlopeScaledDepthBias := 0.0f
    val () = desc.DepthClipEnable := 1
    val () = desc.ScissorEnable := 1
    val () = desc.MultisampleEnable := 0
    val () = desc.AntialiasedLineEnable := 0
    var it: Com(DkRaster)?
    val r = ID3D11Device_CreateRasterizerState(device, desc, it)
in
    dx_made("CreateRasterizerState", r, it)
end

implement states_build(device) = let
    val blend = blend_make(device)
    val sampler = sampler_make(device)
    val raster = raster_make(device)
in
    if both(is_there(blend), both(is_there(sampler), is_there(raster))) then let
        val+ ~Some_vt(a) = blend
        val+ ~Some_vt(b) = sampler
        val+ ~Some_vt(c) = raster
    in
        StatesReady(@{blend = a, sampler = b, raster = c})
    end else let
        val () = maybe_free(blend)
        val () = maybe_free(sampler)
        val () = maybe_free(raster)
    in
        StatesRefused()
    end
end

implement states_free(states) = let
    val @{blend = blend, sampler = sampler, raster = raster} = states
    val () = dx_release(blend)
    val () = dx_release(sampler)
in
    dx_release(raster)
end

(* ---- Buffers ---- *)

fn ring_make(device: !Com(DkDevice)):<1> [ok:bool] Maybe(DkRing, ok) = let
    var desc: BufferDesc(RING_BYTES)?
    val () = desc.ByteWidth := g1int2uint_int_uint(RING_BYTES)
    val () = desc.Usage := USAGE_DYNAMIC
    val () = desc.BindFlags := BIND_VERTICES
    val () = desc.CPUAccessFlags := WRITTEN_BY_PROCESSOR
    val () = desc.MiscFlags := 0u
    val () = desc.StructureByteStride := 0u
    var it: Com(DkRing)?
    val r = ring_create(device, desc, the_null_ptr, it)
in
    dx_made("CreateBuffer", r, it)
end

fn constants_make{n:pos | n <= 1024}(
    device: !Com(DkDevice),
    n: int(n)
):<1> [ok:bool] Maybe(DkConstants(n), ok) = let
    var desc: BufferDesc(4 * n)?
    val () = desc.ByteWidth := g1int2uint_int_uint(4 * n)
    val () = desc.Usage := USAGE_DEFAULT
    val () = desc.BindFlags := BIND_CONSTANTS
    val () = desc.CPUAccessFlags := 0u
    val () = desc.MiscFlags := 0u
    val () = desc.StructureByteStride := 0u
    var it: Com(DkConstants(n))?
    val r = constants_create(device, desc, the_null_ptr, it)
in
    dx_made("CreateBuffer", r, it)
end

implement stores_build(device) = let
    val ring = ring_make(device)
    val frame = constants_make(device, REGISTER_FLOATS)
    val shade = constants_make(device, REGISTER_FLOATS)
    val blur = constants_make(device, REGISTER_FLOATS)
    val round = constants_make(device, ROUND_FLOATS)
in
    if both(
        is_there(ring),
        both(is_there(frame), both(is_there(shade), both(is_there(blur), is_there(round))))
    )
    then let
        val+ ~Some_vt(a) = ring
        val+ ~Some_vt(b) = frame
        val+ ~Some_vt(c) = shade
        val+ ~Some_vt(d) = blur
        val+ ~Some_vt(e) = round
    in
        StoresReady(@{ring = a, frame = b, shade = c, blur = d, round = e})
    end else let
        val () = maybe_free(ring)
        val () = maybe_free(frame)
        val () = maybe_free(shade)
        val () = maybe_free(blur)
        val () = maybe_free(round)
    in
        StoresRefused()
    end
end

implement stores_free(stores) = let
    val @{ring = ring, frame = frame, shade = shade, blur = blur, round = round} = stores
    val () = dx_release(ring)
    val () = dx_release(frame)
    val () = dx_release(shade)
    val () = dx_release(blur)
in
    dx_release(round)
end

implement states_drop(built) =
    case+ built of
    | ~StatesReady(states) => states_free(states)
    | ~StatesRefused() => ()

implement stores_drop(built) =
    case+ built of
    | ~StoresReady(stores) => stores_free(stores)
    | ~StoresRefused() => ()
