(* What the Direct3D 11 device holds (gfx_gpu/gpu_dev.sats GpuDev). No header of Direct3D comes with this file: the whole
   program sees it through Rend, the calls are in gfx_dx/d3d11_c.sats. *)
staload "foundation/pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_dx/dx_object.sats"

(* The number of a texture in the device's list; 0 is none. A number that is not in the list any more names nothing. *)
typedef GpuTexState = @{
    name = uint
}

(* Every texture there is, the oldest first: the glyphs of the text are among them, and asked for most. *)
datavtype Textures(int) =
    | TexturesEnd(0) of ()
    (* its number, its width and height *)
    | {n:nat} TextureHeld(n + 1) of (uint, Com(DkTexture), Com(DkSource), PxPos, PxPos, Textures(n))

vtypedef Textures = [n:nat] Textures(n)

(* What the frame is drawn in: the buffer of the chain, and a view of it. *)
datavtype FrameTarget =
    | TargetNone of ()
    | TargetReady of (Com(DkTexture), Com(DkTarget))

(* None once the device is gone and let go of it. *)
datavtype FrameChain =
    | ChainNone of ()
    | ChainHeld of (Com(DkChain))

vtypedef Programs = @{
    vertex = Com(DkVertexProgram),
    layout = Com(DkVertexLayout),
    quad = Com(DkPixelProgram),
    blur = Com(DkPixelProgram),
    round = Com(DkPixelProgram)
}

vtypedef States = @{
    blend = Com(DkBlend),
    sampler = Com(DkSampler),
    raster = Com(DkRaster)
}

(* The ring of vertices, and the constants of each program. *)
vtypedef Stores = @{
    ring = Com(DkRing),
    frame = Com(DkConstants(4)),
    shade = Com(DkConstants(4)),
    blur = Com(DkConstants(4)),
    round = Com(DkConstants(12))
}

(* The pixel program the context has. *)
datatype Running =
    | RunsQuad
    | RunsBlur
    | RunsRound

datavtype GpuDevState =
    GPU_DX of @{
        device = Com(DkDevice),
        context = Com(DkContext),
        chain = FrameChain,
        programs = Programs,
        states = States,
        stores = Stores,
        target = FrameTarget,
        (* the size of the chain's buffers, as the vertex program was told it; 0 before the first frame *)
        w = PxNat,
        h = PxNat,
        (* how many vertices of the ring are taken *)
        used = [u:nat | u <= 32768] int(u),
        textures = Textures,
        (* the name for the next texture *)
        next = uint,
        (* the texture the context samples; none when it samples none *)
        bound = GpuTexState,
        running = Running,
        (* the shade the quad program was told *)
        shade = Shade,
        captured = GpuTexState,
        captured_w = PxNat,
        captured_h = PxNat,
        (* no buffer could be had to draw in, and no vertices handed over: each is logged once, until it can be *)
        unfit = bool,
        undrawn = bool
    }
