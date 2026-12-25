(* The Direct3D 11 device over a window's swap chain, for the directory that opens and shows it (src/surf_dx_win32): the
   only file of this directory that one imports. *)
staload "gfx_gpu/gpu_dev.sats"
staload OBJECT = "gfx_dx/dx_object.sats"

(* One reference to each: gfx_dx/dx_object.sats. *)
vtypedef DxBatchDevice = GpuDev
vtypedef DxDevice = $OBJECT.Com($OBJECT.DkDevice())
vtypedef DxContext = $OBJECT.Com($OBJECT.DkContext())
vtypedef DxChain = $OBJECT.Com($OBJECT.DkChain())
vtypedef DxTexture = $OBJECT.Com($OBJECT.DkTexture())
vtypedef DxDxgiDevice = $OBJECT.Com($OBJECT.DkDxgiDevice())
vtypedef DxAdapter = $OBJECT.Com($OBJECT.DkAdapter())
vtypedef DxFactory = $OBJECT.Com($OBJECT.DkFactory())

fun dx_release{k:$OBJECT.DxKind}(it: $OBJECT.Com(k)):<!ref,!wrt> void

(* ---- What a call answers ---- *)

datatype DxAnswer =
    | DxDone
    (* nothing of the window is seen: the frame was not shown, and the call did not wait for the screen *)
    | DxOccluded
    (* the device is gone, with every texture of it: no call of it does anything any more *)
    | DxLost
    | DxFailed

fun dx_answer{r:int}(r: int(r)):<> DxAnswer
(* The word of the log for why a call failed; "none" for one that did not. *)
fun dx_reason{r:int}(r: int(r)):<> string

(* A call failed: it and the reason are logged. That the device is gone is not: the frame that is not shown tells it. *)
fun dx_call_failed{r:int}(call: string, r: int(r)):<1> void
(* What a call that makes an object leaves of it: the object, or, logged, none. *)
fun dx_made{k:$OBJECT.DxKind}{r:int}(
    call: string,
    r: int(r),
    it: &opt($OBJECT.Com(k), r >= 0) >> $OBJECT.Com(k)?
):<1> $OBJECT.Maybe(k, r >= 0)

(* ---- Opening ---- *)

datavtype DxStart =
    | DxStarted of (DxDevice, DxContext)
    (* logged *)
    | DxNotStarted of ()

(* The graphics card, or, without one that will do, the processor in its place (WARP). *)
fun dx_start():<1> DxStart

datavtype DxOpening =
    | DxReady of GpuDev
    (* logged; nothing of it is kept *)
    | DxRefused of ()

(* The programs and what they need, drawing in the chain's buffer. The device of the batch renderer holds references of
   its own, and gives the chain the size of the frames. *)
fun dx_device_open(device: !DxDevice, chain: !DxChain):<1> DxOpening
(* A device that is gone lets go of the chain, for a window has one at a time. It draws nothing from then on. *)
fun dx_device_let_go(gone: !DxBatchDevice):<1> void
(* next takes the place of gone, which is closed: no texture next will make has the name of one of gone. *)
fun dx_device_follows(next: !DxBatchDevice, gone: DxBatchDevice):<1> void

(* ---- The last frame ---------------------------------------------------------------

   What a buffer of the chain holds once it was shown is not defined, so the frame is kept in a texture of its own. *)
datavtype DxKept =
    | DxKeptNone of ()
    (* its width and height *)
    | DxKeptFrame of (DxTexture, uint, uint)

fun dx_kept_free(kept: DxKept):<!ref,!wrt> void
(* The frame that is drawn and not shown yet. *)
fun dx_frame_keep(device: !DxDevice, context: !DxContext, chain: !DxChain, kept: DxKept):<1> DxKept
(* The kept frame is the one to be shown next; false when there is none, or none of the size of the chain. *)
fun dx_frame_again(context: !DxContext, chain: !DxChain, kept: !DxKept):<!ref,!wrt> bool
(* Why the device is gone; "none" while it is there. *)
fun dx_lost_reason(device: !DxDevice):<!ref,!wrt> string
