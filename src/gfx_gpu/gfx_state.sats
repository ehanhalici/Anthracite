(* What a renderer drawing through a graphics card holds (gfx/gfx.sats Rend): the device and the batch
   that waits for it. *)
staload "mem.sats"
staload "foundation/pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_gpu/gpu_dev.sats"

typedef TexState = GpuTex

(* The edges a quad may reach without moving the scissor, in vertex coordinates. *)
typedef QuadRoom = @{
    left = float,
    top = float,
    right = float,
    bottom = float
}

(* Whether the scissor cuts a quad of the batch: a cut batch is drawn under that scissor and no
   other. *)
datatype BatchHold =
    | BatchLoose
    | BatchCut

datavtype RendState =
    REND of @{
        dev = GpuDev,
        (* the screen has finer pixels than the program *)
        fine = bool,
        batch = Buf,
        (* the clip in force; the whole viewport when none is pushed *)
        clip = RenderClipBox,
        (* the clip the scissor is set to, the one the batch is drawn under; the whole viewport when
           the scissor is off *)
        scissor = RenderClipBox,
        room = QuadRoom,
        (* the clips the quads of a loose batch were queued under, besides the clip in force *)
        reach = QuadRoom,
        hold = BatchHold,
        nvert = VertexCount,
        mode = Shade,
        tex = GpuTex,
        vw = PxPos,
        vh = PxPos
    }
