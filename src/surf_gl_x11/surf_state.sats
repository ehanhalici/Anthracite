(* What OpenGL in an X11 window holds besides the device: the GLX context, and the lists its choice came
   from. No GLX header comes with this file. *)
datavtype SurfConfig =
    GLX_CONFIG of @{fb = ptr, vi = ptr, list = ptr}

datavtype SurfState =
    GLX_SURFACE of @{ctx = ptr, vi = ptr, list = ptr}
