(* What a renderer drawing with the processor holds (gfx/gfx.sats Rend): the pixels of the frame, the
   list of what the frame draws, and what the pictures and glyphs are drawn from. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_cpu/cpu_ink.sats"
staload "gfx_cpu/cpu_place.sats"
staload "gfx_cpu/cpu_bands.sats"
staload "gfx_cpu/cpu_textures.sats"
staload "gfx_cpu/cpu_blur.sats"
staload "gfx_cpu/cpu_list.sats"

typedef TexState = TexName

(* The c pixels at p of a frame of h rows are here, or lent to the surface that shows them
   (gfx_cpu/frame_out.sats): then the type of the renderer names them, so that nothing else can be given
   back. *)
dataview PixelsAt(p:addr,c:int,h:int,l:addr,d:int,g:int,here:bool) =
    | PixelsHere(p, c, h, null, 0, 0, true) of array_v(Pixel, p, c)
    | PixelsLent(p, c, h, p, c, h, false) of ()

(* A frame of h rows of w pixels from p on, in storage that a smaller frame keeps. *)
datavtype Canvas(w:int,h:int,l:addr,d:int,g:int,here:bool) =
    {p:addr}{n,c:nat | n <= c; c <= PIXELS_MAX} CANVAS(w, h, l, d, g, here) of (
        MUL(h, w, n), PixelsAt(p, c, h, l, d, g, here), mfree_gc_v(p) | ptr(p),
        int(c),
        int(w),
        int(h)
    )

(* Whether the texels may still change under what is written down. *)
datatype Waiting =
    (* what the caller writes no waiting piece reads *)
    | WaitingFree
    (* rend_flush was called: the pieces are painted before a texel that they read changes *)
    | WaitingFirst

(* What the blurs of the frame being written down read. *)
datatype Capture =
    | CaptureNone
    | CaptureTaken

typedef RendWords = @{
    clip = RenderClipBox,
    (* the clip as pixels of the frame *)
    room = PixelBox,
    (* the height of the window: the frame has fewer rows when it is too large *)
    window_h = PxPos,
    waiting = Waiting,
    capture = Capture,
    (* of the frame as it was captured *)
    captured = Digest,
    (* the last stamp a texture got *)
    stamp = TexStamp,
    (* the last drawing that changed the pixels, and the last one the window got *)
    age = FrameAge,
    presented = FrameAge
}

datavtype RendBox(l:addr,d:int,g:int,here:bool) =
    {w,h:pos | w <= PX_MAX; h <= PX_MAX}{k,m,j:nat | j <= k} REND(l, d, g, here) of (
        Canvas(w, h, l, d, g, here),
        Bands(h),
        Pieces(k),
        (* how many of the pieces are painted: the pixels hold a whole earlier frame while none is, and
           a part of this one, with the alpha OpenGL keeps in its buffer, once some are *)
        int(j),
        Shapes(m),
        Shelf,
        Copy,
        RendWords
    )

vtypedef RendState = RendBox(null, 0, 0, true)
