(* What the Direct3D 11 device holds (gfx_gpu/gpu_dev.sats GpuDev). No header of Direct3D comes with this file. *)
typedef GpuTexState = ptr

datavtype GpuDevState =
    GPU_DX of ()
