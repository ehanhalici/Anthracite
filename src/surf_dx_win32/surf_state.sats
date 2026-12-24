(* What Direct3D 11 needs of a window of Windows between two frames (win_win32/w32_surface.sats). No header of Direct3D
   comes with this file. *)
staload "gfx_dx/dx_device.sats"

(* How the frame shown last went: each change is logged, not each frame. *)
datatype Showing =
    | ShowingWell
    | ShowingFails
    (* the device is gone and stays so: the program goes on without a picture *)
    | ShowingEnded

datavtype SurfState =
    (* the window is there, the renderer not yet *)
    | DX_SURFACE_BARE of ()
    | DX_SURFACE of (DxDevice, DxContext, DxChain, DxKept, Showing)
