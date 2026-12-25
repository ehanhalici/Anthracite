(* What Direct3D 11 needs of a window of Windows between two frames (win_win32/w32_surface.sats). No header of Direct3D
   comes with this file. *)
staload "foundation/doc_pixel.sats"
staload "gfx_dx/dx_device.sats"

(* A reading of os/process.sats mono_ns. *)
typedef TriedAt = [v:nat | v <= I64_MAX] llint(v)

(* How the frame shown last went: each change is logged, not each frame. *)
datatype Showing =
    | ShowingWell
    | ShowingFails
    (* the device is gone: the next frame needs another *)
    | ShowingEnded

datavtype SurfState =
    (* the window is there, the renderer not yet *)
    | DX_SURFACE_BARE of ()
    | DX_SURFACE of (DxDevice, DxContext, DxChain, DxKept, Showing)
    (* the device is gone, and at this time of the monotonic clock no other could be had: there is no picture *)
    | DX_SURFACE_GONE of (TriedAt)
