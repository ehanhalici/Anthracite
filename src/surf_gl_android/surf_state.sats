(* What drawing with OpenGL ES in an Android window holds besides the window: the EGL display and context, the surface
   over the window while there is one, and a surface of one pixel nobody sees, which the context draws in when there is
   none: so the textures stay while the program is off the screen. No EGL header comes with this file.

   Each right is a linear proof, erased at compile time: only the call that makes a thing gives one
   (surf_gl_android/egl_c.sats) and only the call that ends it takes it back. *)
staload "win_android/native_window.sats"

(* The display at p, begun; n things made of it are still there: surfaces, and the context. *)
absview EglDisplay(p:addr,n:int)
absview EglContext(c:addr,p:addr)
(* The surface at e over the window at w, or over none when w is null; with current the context draws in it now. *)
absview EglSurface(e:addr,p:addr,w:addr,current:bool)

datavtype Screen(p:addr,int) =
    | ScreenNone(p, 0) of ()
    | {e,w:agz} ScreenOver(p, 1) of (EglSurface(e, p, w, true) | ptr(e), ptr(w))

typedef Kept(p:addr,c:addr,b:addr) = @{
    display = ptr(p),
    context = ptr(c),
    (* the configuration all are made with: the display's own *)
    config = ptr,
    blank = ptr(b),
    (* the context is another than the renderer was opened over *)
    anew = bool,
    (* a frame was refused, and the log says so *)
    troubled = bool
}

datavtype SurfState =
    | {p,c,b:agz}{n:nat | n <= 1} GLES_SURFACE of (
          EglDisplay(p, n + 2), EglContext(c, p), EglSurface(b, p, null, n == 0) | Kept(p, c, b),
          Screen(p, n)
      )
    (* the context is gone and no other could be had: there is no picture until the next window *)
    | GLES_GONE of ()
