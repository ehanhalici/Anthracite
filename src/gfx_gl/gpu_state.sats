(* What the OpenGL device holds (gfx_gpu/gpu_dev.sats GpuDev). No OpenGL header comes with this file:
   the whole program sees it through Rend, the calls are in gfx_gl/gl.sats. *)
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"

(* The names OpenGL gives its objects. Each kind has a type of its own, so a call takes no other kind
   for it and no plain number; the calls of gfx_gl/gl.sats are their only source. In C each is a GLuint:
   tools/lint/c_bindings.py compares this spelling with the C declarations. *)
abst@ype GlProgram = $extype "unsigned int"
abst@ype GlVertexArray = $extype "unsigned int"
abst@ype GlBuffer = $extype "unsigned int"
(* A texture, or none (gfx_gl/gl.sats NO_TEXTURE). *)
abst@ype GpuTexState = $extype "unsigned int"

(* Where a program keeps one uniform. glGetUniformLocation is its only source and glUniform* its only
   use. The C type is int (GLint). *)
abst@ype UniformLoc = $extype "int"

datavtype GpuDevState =
    GPU_GL of @{
        prog = GlProgram,
        blur_prog = GlProgram,
        rect_prog = GlProgram,
        blur_tex = GpuTexState,
        vao = GlVertexArray,
        vbo = GlBuffer,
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
        (* the screen under the frame; its size is that of the frame until one is told *)
        density = Density,
        screen_w = PxPos,
        screen_h = PxPos,
        (* the size of the blur texture; 0 before the first capture *)
        blur_w = PxNat,
        blur_h = PxNat
    }
