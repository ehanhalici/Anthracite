(* The renderer over a device its backend has opened (the src/surf_ directories). *)
staload "gfx/gfx.sats"
staload "gfx_gpu/gpu_dev.sats"

fun render_over(dev: GpuDev): Rend
(* Between two frames the renderer goes on over what change makes of its device: the same one, or another after it closed
   that. *)
fun render_device_change{e:vt@ype}(
    r: !Rend,
    change: (GpuDev, &e >> _) -<fun1> GpuDev,
    env: &e >> _
):<1> void
