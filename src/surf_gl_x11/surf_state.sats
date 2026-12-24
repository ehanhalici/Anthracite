(* What OpenGL in an X11 window holds besides the device: the GLX context. No GLX header comes with this
   file. *)

(* The context at l is there: glXDestroyContext ends it, once. *)
absview GlxContext(l:addr)

(* The configuration the window's visual came from: the server's own, nothing to free. *)
datavtype SurfConfig =
    GLX_CONFIG of ptr

datavtype SurfState =
    | {l:agz} GLX_SURFACE of (GlxContext(l) | ptr(l))
