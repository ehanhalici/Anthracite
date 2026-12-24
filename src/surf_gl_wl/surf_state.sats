(* What drawing with OpenGL in a Wayland window holds besides the window: the device of the graphics card,
   the EGL display and context over it, the surface the frames are drawn into, and the ones of an earlier
   size the compositor still shows a frame of. No EGL or GBM header comes with this file.

   Each right below is a linear proof, erased at compile time: only the call that makes a thing gives one
   (surf_gl_wl/gbm.sats, surf_gl_wl/egl.sats) and only the call that ends it takes it back. A right counts
   what hangs on its thing, and what something hangs on cannot be ended: an order that a driver would answer
   with a crash does not type-check. *)
staload "foundation/pixel.sats"
staload "mem.sats"
staload "win_wl/wl_surface.sats"

(* The device at l over the open descriptor d, which is lent to it until it is gone. n things made of it are
   still there: surfaces, and the EGL display. *)
absview GbmDevice(l:addr,d:int,n:int)
(* The surface at s of the device at l: k of its buffers are locked, and with drawn an EGL surface draws into
   it. *)
absview GbmSurface(s:addr,l:addr,k:int,drawn:bool)
(* The buffer at b, locked: nothing draws into it until it is given back to the surface at s. *)
absview GbmBuffer(b:addr,s:addr)
(* The display at p over the device at l; n things made of it are still there: surfaces, and the context. *)
absview EglDisplay(p:addr,l:addr,n:int)
(* The context at c of the display at p; with current it is the one that draws. *)
absview EglContext(c:addr,p:addr,current:bool)
(* The surface at e of the display at p, which draws into the surface at s; with current the context draws in
   it now. *)
absview EglSurface(e:addr,s:addr,p:addr,current:bool)

(* ---- Frames ---- *)

(* How many buffers of one surface the compositor has at most. Mesa has four of a surface, and draws the next
   frame into the last one when all four are locked, whoever reads it by then (measured, Mesa 26.1.8): one is
   always left to draw in. *)
stadef FRAMES_OUT_MAX = 3

macdef FRAMES_OUT_MAX = 3

(* The locked buffers of the surface at s, and the place of the window each is at. *)
datavtype Frames(s:addr,int) =
    | FramesNone(s, 0) of ()
    | {b:agz}{k:nat} FramesMore(s, k + 1) of (GbmBuffer(b, s) | ptr(b), FramePlace, Frames(s, k))

(* A surface of the card and the EGL surface over it. *)
datavtype Screen(l:addr,p:addr,k:int,current:bool) =
    | {s,e:agz} SCREEN(l, p, k, current) of (
          GbmSurface(s, l, k, true), EglSurface(e, s, p, current) | ptr(s),
          ptr(e),
          Frames(s, k)
      )

(* The surfaces of earlier sizes: each has a frame at a place of the window, so there are never more of them
   than places. *)
datavtype Retired(l:addr,p:addr,int) =
    | RetiredNone(l, p, 0) of ()
    | {k,n:nat | k <= FRAMES_OUT_MAX} RetiredMore(l, p, n + 1) of (
          Screen(l, p, k, false),
          Retired(l, p, n)
      )

(* ---- The state ---- *)

(* How the pixels of a buffer may lie: count of them, told by the compositor and known to the card; with none
   the driver chooses, and says so to nobody (surf_gl_wl/card_node.sats MODIFIER_UNSAID). *)
datavtype Layouts =
    {a:agz} LAYOUTS of (
        array_v(Wide, a, CARD_MODIFIERS_MAX), mfree_gc_v(a) | ptr(a),
        natLte(CARD_MODIFIERS_MAX)
    )

(* What went wrong last, so that a line of the log is written when it begins and not with every frame. *)
datatype Trouble =
    | TroubleNone
    (* there is no surface of the size of the window *)
    | TroubleSize
    (* a frame that was drawn did not get out of the driver *)
    | TroubleFrame

datavtype SurfState =
    | {l,p,c:agz}{d:nat}{k,n:nat | k <= FRAMES_OUT_MAX; n <= FRAME_PLACES} GL_SURFACE of (
          GbmDevice(l, d, n + 2), EglDisplay(p, l, n + 2), EglContext(c, p, true) | @{
              fd = int(d),
              device = ptr(l),
              display = ptr(p),
              context = ptr(c),
              (* the EGL configuration the context and the surfaces are made with: the display's own *)
              config = ptr,
              layouts = Layouts,
              screen = Screen(l, p, k, true),
              retired = Retired(l, p, n),
              (* the size of the screen, and what is wrong *)
              w = PxPos,
              h = PxPos,
              trouble = Trouble
          }
      )
