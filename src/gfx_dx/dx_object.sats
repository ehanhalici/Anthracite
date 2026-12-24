(* The objects of Direct3D 11 and DXGI as this program holds them. No header of Direct3D comes with this file: the whole
   program sees it through GpuDev, the calls are in gfx_dx/d3d11_c.sats and surf_dx_win32/dxgi_c.sats.

   A Com(k) is one reference to an object of kind k that is there. Only the calls that give a reference make one
   and only com_release (d3d11_c.sats) takes it, so on every path each reference is given back exactly once. An object
   keeps what it needs of the others itself: they may be released in any order. *)
datasort DxKind =
    | DkDevice of ()
    | DkContext of ()
    | DkChain of ()
    (* a compiled program, not yet given to the card *)
    | DkCode of ()
    | DkVertexProgram of ()
    | DkPixelProgram of ()
    | DkVertexLayout of ()
    | DkBlend of ()
    | DkSampler of ()
    | DkRaster of ()
    (* the vertices of the draws, and n constants of four bytes for a program *)
    | DkRing of ()
    | DkConstants of (int)
    | DkTexture of ()
    (* a texture as a program reads it, and as a frame is drawn in it *)
    | DkSource of ()
    | DkTarget of ()
    (* what a swap chain is made by *)
    | DkDxgiDevice of ()
    | DkAdapter of ()
    | DkFactory of ()

absvtype Com(k:DxKind) = ptr

(* An object, or none when it could not be made. *)
vtypedef Maybe(k:DxKind,there:bool) = option_vt(Com(k), there)
