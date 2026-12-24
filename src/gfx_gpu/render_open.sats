(* The renderer over a device its backend has opened (the src/surf_ directories). *)
staload "gfx/gfx.sats"
staload "gfx_gpu/gpu_dev.sats"

fun render_over(dev: GpuDev): Rend
