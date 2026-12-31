(* The device of the batch renderer (gfx_gpu/gpu_dev.sats) in Direct3D 11. The context keeps what it is told, so a draw
   tells it only what is another than for the draw before. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "gfx_gpu/vertex_layout.hats"
#include "foundation/checked_ix.hats"

staload "airlock.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_gpu/gpu_dev.sats"
staload "gfx_dx/dx_object.sats"
staload "gfx_dx/dx_numbers.sats"
staload "gfx_dx/d3d11_c.sats"
staload "gfx_dx/gpu_state.sats"
staload "gfx_dx/dx_build.sats"
staload "gfx_dx/dx_textures.sats"
staload "gfx_dx/dx_device.sats"

implement gpu_tex_none() = @{name = 0u}

implement gpu_tex_same(a, b) = a.name = b.name

fn f_of{n:int}(n: int(n)):<> float = anth_d2f(n_i2d(n))

(* ---- Opening ---- *)

(* A device of the driver, at the best of the levels its programs need. *)
fn started(driver: uint):<1> DxStart = let
    var levels = @[uint][3] (LEVEL_11_0, LEVEL_10_1, LEVEL_10_0)
    var device: Com(DkDevice)?
    var context: Com(DkContext)?
    val r = D3D11CreateDevice(
        the_null_ptr,
        driver,
        the_null_ptr,
        SINGLE_THREADED,
        levels,
        3u,
        SDK_VERSION,
        device,
        the_null_ptr,
        context
    )
in
    if r >= 0 then let
        prval () = opt_unsome(device)
        prval () = opt_unsome(context)
    in
        DxStarted(device, context)
    end else let
        prval () = opt_unnone(device)
        prval () = opt_unnone(context)
        val () = println!("event=dx_device status=failed reason=", dx_reason(r), " answer=", r)
    in
        DxNotStarted()
    end
end

implement dx_start() =
    case+ started(DRIVER_HARDWARE) of
    | ~DxStarted(device, context) => DxStarted(device, context)
    | ~DxNotStarted() => let
            val () =
                println!("event=dx_device status=degraded reason=no_graphics_card fallback=warp")
        in
            started(DRIVER_WARP)
        end

(* References of its own to the device, its context and the chain. *)
vtypedef Shared = @{
    device = Com(DkDevice),
    context = Com(DkContext),
    chain = Com(DkChain)
}

datavtype Sharing =
    | SharedReady of Shared
    | SharedRefused of ()

fn device_shared(device: !Com(DkDevice)):<1> [ok:bool] Maybe(DkDevice, ok) = let
    var face: Guid = IID_DEVICE
    var it: Com(DkDevice)?
    val r = device_again(device, face, it)
in
    dx_made("QueryInterface", r, it)
end

fn chain_shared(chain: !Com(DkChain)):<1> [ok:bool] Maybe(DkChain, ok) = let
    var face: Guid = IID_CHAIN
    var it: Com(DkChain)?
    val r = chain_again(chain, face, it)
in
    dx_made("QueryInterface", r, it)
end

fn shared(device: !Com(DkDevice), chain: !Com(DkChain)):<1> Sharing = let
    val device = device_shared(device)
    val chain = chain_shared(chain)
in
    if both(is_there(device), is_there(chain)) then let
        val+ ~Some_vt(device) = device
        val+ ~Some_vt(chain) = chain
        var context: Com(DkContext)?
        val () = ID3D11Device_GetImmediateContext(device, context)
    in
        SharedReady(@{device = device, context = context, chain = chain})
    end else let
        val () = maybe_free(device)
        val () = maybe_free(chain)
    in
        SharedRefused()
    end
end

fn shared_free(shared: Shared):<!ref,!wrt> void = let
    val @{device = device, context = context, chain = chain} = shared
    val () = dx_release(chain)
    val () = dx_release(context)
in
    dx_release(device)
end

(* Every sample of a pixel: there is one. *)
macdef ALL_SAMPLES = 0xffffffffu

(* What the constants of the programs are found at: gfx_dx/hlsl_sources.sats. *)
macdef SHADE_PLACE = 0u
macdef BLUR_PLACE = 1u
macdef ROUND_PLACE = 2u

(* What stays from the first frame to the last. *)
fn context_set(
    context: !Com(DkContext),
    programs: !Programs,
    states: &States,
    stores: &Stores
):<!ref,!wrt> void = let
    (* the sizes gfx_dx/dx_numbers.sats counts with *)
    prval () = prop_verify{RING_BYTES == VERTEX_BYTES * RING_VERTICES}()
    val bytes: int(VERTEX_BYTES) = RENDER_VERTEX_BYTES
    var stride: uint = u_of(bytes)
    var offset: uint = 0u
    val () = ID3D11DeviceContext_IASetPrimitiveTopology(context, TRIANGLES)
    val () = ID3D11DeviceContext_IASetInputLayout(context, programs.layout)
    val () = ID3D11DeviceContext_IASetVertexBuffers(context, 0u, 1u, stores.ring, stride, offset)
    val () = ID3D11DeviceContext_VSSetShader(context, programs.vertex, the_null_ptr, 0u)
    val () = ID3D11DeviceContext_VSSetConstantBuffers(context, 0u, 1u, stores.frame)
    val () = ID3D11DeviceContext_PSSetShader(context, programs.quad, the_null_ptr, 0u)
    val () = ID3D11DeviceContext_PSSetConstantBuffers(context, SHADE_PLACE, 1u, stores.shade)
    val () = ID3D11DeviceContext_PSSetConstantBuffers(context, BLUR_PLACE, 1u, stores.blur)
    val () = ID3D11DeviceContext_PSSetConstantBuffers(context, ROUND_PLACE, 1u, stores.round)
    val () = ID3D11DeviceContext_PSSetSamplers(context, 0u, 1u, states.sampler)
    val () = ID3D11DeviceContext_RSSetState(context, states.raster)
in
    ID3D11DeviceContext_OMSetBlendState(context, states.blend, the_null_ptr, ALL_SAMPLES)
end

(* The quad program is told a shade. *)
fn shade_sent(context: !Com(DkContext), stores: !Stores, shade: Shade):<!ref,!wrt> void = let
    var numbers = @[intGte(~1)][4] (0)
    val () = numbers.[0] := shade_code(shade)
in
    numbers_sent(context, stores.shade, 0u, the_null_ptr, numbers, 0u, 0u)
end

fn device_over(shared: Shared, programs: Programs, states: States, stores: Stores):<1> GpuDev = let
    val @{device = device, context = context, chain = chain} = shared
    var states = states
    var stores = stores
    val () = context_set(context, programs, states, stores)
    val () = shade_sent(context, stores, ShadeNone())
in
    GPU_DX(@{
        device = device,
        context = context,
        chain = ChainHeld(chain),
        programs = programs,
        states = states,
        stores = stores,
        target = TargetNone(),
        w = 0,
        h = 0,
        used = RING_VERTICES,
        textures = TexturesEnd(),
        next = 1u,
        bound = gpu_tex_none(),
        running = RunsQuad(),
        shade = ShadeNone(),
        captured = gpu_tex_none(),
        captured_w = 0,
        captured_h = 0,
        unfit = false,
        undrawn = false
    })
end

(* All of them, or none is kept. *)
fn device_of(
    shared: Shared,
    programs: ProgramsBuilt,
    states: StatesBuilt,
    stores: StoresBuilt
):<1> DxOpening =
    case+ programs of
    | ~ProgramsReady(programs) => (
            case+ states of
            | ~StatesReady(states) => (
                    case+ stores of
                    | ~StoresReady(stores) => DxReady(device_over(shared, programs, states, stores))
                    | ~StoresRefused() => let
                            val () = programs_free(programs)
                            val () = states_free(states)
                            val () = shared_free(shared)
                        in
                            DxRefused()
                        end
                )
            | ~StatesRefused() => let
                    val () = programs_free(programs)
                    val () = stores_drop(stores)
                    val () = shared_free(shared)
                in
                    DxRefused()
                end
        )
    | ~ProgramsRefused() => let
            val () = states_drop(states)
            val () = stores_drop(stores)
            val () = shared_free(shared)
        in
            DxRefused()
        end

implement dx_device_open(device, chain) =
    case+ shared(device, chain) of
    | ~SharedRefused() => DxRefused()
    | ~SharedReady(shared) => let
            val programs = programs_build(shared.device)
            val states = states_build(shared.device)
            val stores = stores_build(shared.device)
        in
            device_of(shared, programs, states, stores)
        end

fn target_free(target: FrameTarget):<!ref,!wrt> void =
    case+ target of
    | ~TargetNone() => ()
    | ~TargetReady(buffer, view) => let
            val () = dx_release(view)
        in
            dx_release(buffer)
        end

fn chain_free(chain: FrameChain):<!ref,!wrt> void =
    case+ chain of
    | ~ChainNone() => ()
    | ~ChainHeld(chain) => dx_release(chain)

implement gpu_close(d) = let
    val+ ~GPU_DX(s) = d
    val () = target_free(s.target)
    val () = textures_free(s.textures)
    val () = programs_free(s.programs)
    val () = states_free(s.states)
    val () = stores_free(s.stores)
    val () = chain_free(s.chain)
    val () = dx_release(s.context)
in
    dx_release(s.device)
end

implement dx_device_let_go(gone) = let
    val+ @GPU_DX(s) = gone
    val () = target_none(s.context, 0u, the_null_ptr, the_null_ptr)
    val () = target_free(s.target)
    val () = s.target := TargetNone()
    val () = chain_free(s.chain)
    val () = s.chain := ChainNone()
in
    fold@(gone)
end

implement dx_device_follows(next, gone) = let
    val+ GPU_DX(was) = gone
    val name = was.next
    val+ @GPU_DX(s) = next
    val () = s.next := name
    prval () = fold@(next)
in
    gpu_close(gone)
end

(* ---- The frame ---- *)

(* A call the frames need answered: a failure is told once, until the call does its work again. *)
fn frame_call{r:int}(failing: &bool >> _, call: string, r: int(r)):<1> void =
    if r >= 0 then
        failing := false
    else let
        val () = if failing then () else dx_call_failed(call, r)
    in
        failing := true
    end

(* The buffer of the chain the next frame is drawn in, and a view of it. *)
fn target_make(
    device: !Com(DkDevice),
    chain: !Com(DkChain),
    failing: &bool >> _
):<1> FrameTarget = let
    var face: Guid = IID_TEXTURE
    var buffer: Com(DkTexture)?
    val r = IDXGISwapChain1_GetBuffer(chain, 0u, face, buffer)
    val () = frame_call(failing, "GetBuffer", r)
in
    if r >= 0 then let
        prval () = opt_unsome(buffer)
        var view: Com(DkTarget)?
        val r = ID3D11Device_CreateRenderTargetView(device, buffer, the_null_ptr, view)
        val () = frame_call(failing, "CreateRenderTargetView", r)
    in
        if r >= 0 then let
            prval () = opt_unsome(view)
        in
            TargetReady(buffer, view)
        end else let
            prval () = opt_unnone(view)
            val () = dx_release(buffer)
        in
            TargetNone()
        end
    end else let
        prval () = opt_unnone(buffer)
    in
        TargetNone()
    end
end

(* The vertex program and the viewport are told the size of the frame. *)
fn view_sent(context: !Com(DkContext), stores: !Stores, w: PxPos, h: PxPos):<!ref,!wrt> void = let
    var constants: Register?
    val () = frame_constants(w, h, constants)
    val () = constants_sent(context, stores.frame, 0u, the_null_ptr, constants, 0u, 0u)
    var port: Viewport?
    val () = port.TopLeftX := 0.0f
    val () = port.TopLeftY := 0.0f
    val () = port.Width := f_of(w)
    val () = port.Height := f_of(h)
    val () = port.MinDepth := 0.0f
    val () = port.MaxDepth := 1.0f
in
    ID3D11DeviceContext_RSSetViewports(context, 1u, port)
end

(* The buffers of the chain get the size, and the one the next frame is drawn in is taken; none when either fails. *)
fn target_of(
    device: !Com(DkDevice),
    chain: !FrameChain,
    failing: &bool >> _,
    w: PxPos,
    h: PxPos
):<1> FrameTarget =
    case+ chain of
    | ChainNone() => TargetNone()
    | ChainHeld(chain) => let
            val r = IDXGISwapChain1_ResizeBuffers(chain, 0u, u_of(w), u_of(h), SAME_FORMAT, 0u)
            val () = frame_call(failing, "ResizeBuffers", r)
        in
            if r >= 0 then
                target_make(device, chain, failing)
            else
                TargetNone()
        end

(* One of the chain's buffers can only be let go of when nothing refers to it. *)
fn frame_fit(d: !GpuDev, w: PxPos, h: PxPos):<1> void = let
    val+ @GPU_DX(s) = d
    val () = target_none(s.context, 0u, the_null_ptr, the_null_ptr)
    val () = target_free(s.target)
    val () = s.target := target_of(s.device, s.chain, s.unfit, w, h)
    val () = view_sent(s.context, s.stores, w, h)
    val () = s.w := w
    val () = s.h := h
in
    fold@(d)
end

fn has_target(d: !GpuDev, w: PxPos, h: PxPos):<> bool = let
    val+ GPU_DX(s) = d
in
    if s.w <> w then
        false
    else if s.h <> h then
        false
    else
        case+ s.target of
        | TargetNone() => false
        | TargetReady(_, _) => true
end

(* Showing a frame takes its buffer from the context. *)
fn target_set(d: !GpuDev, ground: uint):<!ref,!wrt> void = let
    val+ @GPU_DX(s) = d
    val () =
        case+ s.target of
        | TargetNone() => ()
        | @TargetReady(_, view) => let
                var color = @[float][4] (0.0f)
                val () = color.[0] := color_red(ground)
                val () = color.[1] := color_green(ground)
                val () = color.[2] := color_blue(ground)
                val () = color.[3] := color_alpha(ground)
                val () = ID3D11DeviceContext_OMSetRenderTargets(s.context, 1u, view, the_null_ptr)
                val () = ID3D11DeviceContext_ClearRenderTargetView(s.context, view, color)
            in
                fold@(s.target)
            end
in
    fold@(d)
end

implement gpu_scissor(d, w, h, clip) = let
    val+ GPU_DX(s) = d
    val edges = clip_edges(clip)
    var rect: ClipRect?
    val () = rect.left := edges.left
    val () = rect.top := edges.top
    val () = rect.right := edges.right
    val () = rect.bottom := edges.bottom
in
    ID3D11DeviceContext_RSSetScissorRects(s.context, 1u, rect)
end

(* a window of Windows is as fine as the program *)
implement gpu_fit(d, fit) = ()

implement gpu_begin(d, w, h, ground) = let
    val () =
        if has_target(d, w, h) then
            ()
        else
            frame_fit(d, w, h)
    val () = target_set(d, ground)
in
    gpu_scissor(d, w, h, viewport_box(w, h))
end

(* ---- Drawing ---- *)

(* The batch's vertices in the ring, from number at on. *)
fn ring_written{at,n:nat | at + n <= RING_VERTICES}(
    context: !Com(DkContext),
    ring: !Com(DkRing),
    room: RingRoom,
    at: int(at),
    batch: !Buf,
    n: int(n)
):<!ref,!wrt> [r:int] int(r) = let
    var mapped: Mapped(null)?
    val how = (
        case+ room of
        | RingBehind() => MAP_BEHIND
        | RingFresh() => MAP_FRESH
    ): uint
    prval open_pf = unit_v()
    val r = ring_open(open_pf | context, ring, 0u, how, 0u, mapped)
in
    if r >= 0 then let
        prval Some_v(open_pf) = open_pf
        prval () = opt_unsome(mapped)
        (* the address it wrote to, which is known *)
        val _ = vertices_written{..}{at,n}(
            open_pf | ptr_add<byte>(mapped.pData, VERTEX_BYTES * at),
            buf_ptr(batch),
            i2sz(VERTEX_BYTES * n)
        )
        val () = ring_close(open_pf | context, ring, 0u)
    in
        r
    end else let
        prval None_v() = open_pf
        prval () = opt_unnone(mapped)
    in
        r
    end
end

(* The batch goes into the ring and is drawn with what the context has by now. *)
fn batch_draw(d: !GpuDev, batch: !Buf, count: VertexCount):<1> void = let
    val+ @GPU_DX(s) = d
    val place = ring_place(s.used, count)
    val r = ring_written(s.context, s.stores.ring, place.room, place.at, batch, count)
    val () = frame_call(s.undrawn, "Map", r)
    val () =
        if r >= 0 then let
            val () = s.used := place.at + count
        in
            ID3D11DeviceContext_Draw(
                s.context,
                g1int2uint_int_uint(count),
                g1int2uint_int_uint(place.at)
            )
        end else
            s.used := RING_VERTICES
in
    fold@(d)
end

fn is_running(a: Running, b: Running):<> bool =
    case+ a of
    | RunsQuad() => (
            case+ b of
            | RunsQuad() => true
            | RunsBlur() => false
            | RunsRound() => false
        )
    | RunsBlur() => (
            case+ b of
            | RunsQuad() => false
            | RunsBlur() => true
            | RunsRound() => false
        )
    | RunsRound() => (
            case+ b of
            | RunsQuad() => false
            | RunsBlur() => false
            | RunsRound() => true
        )

fn program_run(d: !GpuDev, next: Running):<!ref,!wrt> void = let
    val+ @GPU_DX(s) = d

    fn set(context: !Com(DkContext), program: !Com(DkPixelProgram)):<!ref,!wrt> void =
        ID3D11DeviceContext_PSSetShader(context, program, the_null_ptr, 0u)

    val () =
        if is_running(s.running, next) then
            ()
        else let
            val () = s.running := next
        in
            case+ next of
            | RunsQuad() => set(s.context, s.programs.quad)
            | RunsBlur() => set(s.context, s.programs.blur)
            | RunsRound() => set(s.context, s.programs.round)
        end
in
    fold@(d)
end

fn shade_use(d: !GpuDev, shade: Shade):<!ref,!wrt> void = let
    val+ @GPU_DX(s) = d
    val () =
        if shade_code(s.shade) = shade_code(shade) then
            ()
        else let
            val () = shade_sent(s.context, s.stores, shade)
        in
            s.shade := shade
        end
in
    fold@(d)
end

fn source_use(d: !GpuDev, tex: GpuTex):<!ref,!wrt> void = let
    val+ @GPU_DX(s) = d
    val () =
        if gpu_tex_same(s.bound, tex) then
            ()
        else let
            val () = texture_bind(s.context, s.textures, tex.name)
        in
            s.bound := tex
        end
in
    fold@(d)
end

(* A batch of plain vertices samples nothing, so what the context has stays for the batch after it. *)
fn shade_source(d: !GpuDev, shade: Shade, tex: GpuTex):<!ref,!wrt> void =
    case+ shade of
    | ShadeNone() => ()
    | ShadeSolid() => ()
    | ShadeAlpha() => source_use(d, tex)
    | ShadeRgba() => source_use(d, tex)

implement gpu_draw(d, batch, count, shade, tex) = let
    val () = program_run(d, RunsQuad())
    val () = shade_use(d, shade)
    val () = shade_source(d, shade, tex)
in
    batch_draw(d, batch, count)
end

fn round_sent(d: !GpuDev, shape: RoundRect):<!ref,!wrt> void = let
    val+ GPU_DX(s) = d
    var constants: RoundRegisters?
    val () = round_constants(shape, constants)
in
    constants_sent(s.context, s.stores.round, 0u, the_null_ptr, constants, 0u, 0u)
end

implement gpu_draw_round(d, w, h, batch, count, shape) = let
    val () = program_run(d, RunsRound())
    val () = round_sent(d, shape)
in
    batch_draw(d, batch, count)
end

fn blur_sent(d: !GpuDev, w: PxPos, h: PxPos, radius: PxPos):<!ref,!wrt> void = let
    val+ GPU_DX(s) = d
    var constants: Register?
    val () = blur_constants(w, h, radius, constants)
in
    constants_sent(s.context, s.stores.blur, 0u, the_null_ptr, constants, 0u, 0u)
end

implement gpu_draw_blurred(d, w, h, batch, count, radius) = let
    val () = program_run(d, RunsBlur())
    val () = blur_sent(d, w, h, radius)
    val () = source_use(d, gpu_captured(d))
in
    batch_draw(d, batch, count)
end

(* ---- Textures ---- *)

fn texture_desc(w: PxPos, h: PxPos, format: uint):<!wrt> TextureDesc = let
    var desc: TextureDesc?
    val () = desc.Width := u_of(w)
    val () = desc.Height := u_of(h)
    val () = desc.MipLevels := 1u
    val () = desc.ArraySize := 1u
    val () = desc.Format := format
    val () = desc.SampleDesc.Count := 1u
    val () = desc.SampleDesc.Quality := 0u
    val () = desc.Usage := USAGE_DEFAULT
    val () = desc.BindFlags := BIND_SOURCE
    val () = desc.CPUAccessFlags := 0u
    val () = desc.MiscFlags := 0u
in
    desc
end

fn texture_make(
    device: !Com(DkDevice),
    w: PxPos,
    h: PxPos,
    format: uint
):<1> [ok:bool] Maybe(DkTexture, ok) = let
    var desc = texture_desc(w, h, format)
    var it: Com(DkTexture)?
    val r = texture_create(device, desc, the_null_ptr, it)
in
    dx_made("CreateTexture2D", r, it)
end

fn source_make(
    device: !Com(DkDevice),
    texture: !Com(DkTexture)
):<1> [ok:bool] Maybe(DkSource, ok) = let
    var it: Com(DkSource)?
    val r = ID3D11Device_CreateShaderResourceView(device, texture, the_null_ptr, it)
in
    dx_made("CreateShaderResourceView", r, it)
end

(* The number after the last one goes past 0, which is none. *)
fn name_after(name: uint):<> uint = let
    val next = name + 1u
in
    if next = 0u then 1u else next
end

(* The texture gets a name; none when it, or the view the programs read it through, could not be made. *)
fn texture_named{ok:bool}(
    d: !GpuDev,
    texture: Maybe(DkTexture, ok),
    w: PxPos,
    h: PxPos
):<1> GpuTex =
    case+ texture of
    | ~None_vt() => gpu_tex_none()
    | ~Some_vt(texture) => let
            val+ @GPU_DX(s) = d
        in
            case+ source_make(s.device, texture) of
            | ~None_vt() => let
                    prval () = fold@(d)
                    val () = dx_release(texture)
                in
                    gpu_tex_none()
                end
            | ~Some_vt(source) => let
                    val name = s.next
                    val () = texture_added(s.textures, name, texture, source, w, h)
                    val () = s.next := name_after(name)
                    prval () = fold@(d)
                in
                    @{name = name}
                end
        end

implement gpu_tex_r8(d, w, h) = let
    val+ GPU_DX(s) = d
    val texture = texture_make(s.device, w, h, ONE_BYTE)
in
    texture_named(d, texture, w, h)
end

(* The upload starts at byte off of pixels (inside it, by the call's type). The pointer is only handed to Direct3D, never
   read. *)
implement gpu_tex_sub_r8(pf | d, tex, x, y, w, h, pixels, row, off) = let
    val+ GPU_DX(s) = d
    val part = @{
        x = x,
        y = y,
        w = w,
        h = h,
        from = ptr_add<byte>(bufn_ptr(pixels), off),
        row = row
    }: TexelPart
in
    if texture_written(s.context, s.textures, tex.name, part) then
        ()
    else if tex.name = 0u then
        ()
    else
        println!(
            "event=dx_texture status=rejected reason=outside x=",
            x,
            " y=",
            y,
            " w=",
            w,
            " h=",
            h
        )
end

implement gpu_tex_rgba(pf | d, w, h, pixels) = let
    val+ GPU_DX(s) = d
    var desc = texture_desc(w, h, RGBA_BYTES)
    var texels: Texels?
    val () = texels.pSysMem := bufn_ptr(pixels)
    val () = texels.SysMemPitch := u_of(4 * w)
    val () = texels.SysMemSlicePitch := 0u
    var it: Com(DkTexture)?
    val r = texture_create_of(s.device, desc, texels, it)
    val texture = dx_made("CreateTexture2D", r, it)
in
    texture_named(d, texture, w, h)
end

(* The context lets go of a texture before it is freed: it would keep it. *)
implement gpu_tex_free(d, tex) =
    if tex.name = 0u then
        ()
    else let
        val+ GPU_DX(s) = d
        val sampled = gpu_tex_same(s.bound, tex)
        val () =
            if sampled then
                source_use(d, gpu_tex_none())
            else
                ()
        val+ @GPU_DX(s) = d
        val () = texture_freed(s.textures, tex.name)
    in
        fold@(d)
    end

(* ---- The captured frame ---- *)

implement gpu_captured(d) = let
    val+ GPU_DX(s) = d
in
    s.captured
end

(* The first row of the frame is the first one of the texture. *)
implement gpu_captured_v(y, h) = y / n_i2d(h)

(* A texture as large as the frame, in the format of its buffer. *)
fn capture_prepare(d: !GpuDev, w: PxPos, h: PxPos):<1> void = let
    val+ GPU_DX(s) = d
    val fits = s.captured_w = w andalso s.captured_h = h
in
    if fits then
        ()
    else let
        val () = gpu_tex_free(d, gpu_captured(d))
        val+ GPU_DX(s) = d
        val texture = texture_make(s.device, w, h, BGRA_BYTES)
        val captured = texture_named(d, texture, w, h)
        val there = captured.name <> 0u
        val+ @GPU_DX(s) = d
        val () = s.captured := captured
        val () = s.captured_w := ((if there then w else 0): PxNat)
        val () = s.captured_h := ((if there then h else 0): PxNat)
    in
        fold@(d)
    end
end

(* The frame's buffer has the size and the format of the texture: both were made for a frame of w x h. *)
implement gpu_capture(d, w, h) =
    if has_target(d, w, h) then let
        val () = capture_prepare(d, w, h)
        val+ GPU_DX(s) = d
    in
        case+ s.target of
        | TargetNone() => ()
        | TargetReady(buffer, _) => texture_filled(s.context, s.textures, s.captured.name, buffer)
    end else
        ()
