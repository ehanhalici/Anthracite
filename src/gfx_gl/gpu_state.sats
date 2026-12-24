(* What the OpenGL device holds (gfx_gpu/gpu_dev.sats GpuDev). No OpenGL header comes with this file:
   the whole program sees it through Rend, the calls are in gfx_gl/gl.sats. *)
staload "foundation/pixel.sats"

(* Where a program keeps one uniform. gl_uloc is its only source and glUniform* its only use, so
   no other number passes for a location. The C type is int (GLint): tools/lint/c_bindings.py
   compares this spelling with the C declarations. *)
abst@ype UniformLoc = $extype "int"

(* The name of a texture object; 0 is none. *)
typedef GpuTexState = uint

datavtype GpuDevState =
    GPU_GL of @{
        prog = uint,
        blur_prog = uint,
        rect_prog = uint,
        blur_tex = uint,
        vao = uint,
        vbo = uint,
        loc_view = UniformLoc,
        loc_mode = UniformLoc,
        loc_tex = UniformLoc,
        blur_loc_view = UniformLoc,
        blur_loc_tex = UniformLoc,
        blur_loc_pixel = UniformLoc,
        rect_loc_view = UniformLoc,
        rect_loc_size = UniformLoc,
        rect_loc_radii = UniformLoc,
        rect_loc_border = UniformLoc,
        rect_loc_params = UniformLoc,
        (* the size of the blur texture; 0 before the first capture *)
        blur_w = PxNat,
        blur_h = PxNat
    }
