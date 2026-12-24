(* The numbers the calls of the device take, worked out without it: the constants of the programs in the places
   gfx_dx/hlsl_sources.sats reads them from, the place of a batch in the ring of vertices, and the edges of a
   clip. *)
staload "foundation/pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx_gpu/gpu_dev.sats"

(* ---- Constants ----------------------------------------------------------------

   A program reads its constants in registers of four floats; a constant lies in one register whole. *)
stadef REGISTER_FLOATS = 4
stadef ROUND_FLOATS = 12

macdef REGISTER_FLOATS = 4
macdef ROUND_FLOATS = 12

typedef Register = @[float][4]
typedef RoundRegisters = @[float][12]

(* Frame: the size of the frame. *)
fun frame_constants(w: PxPos, h: PxPos, to: &Register? >> Register):<!wrt> void
(* Blur: how far apart the samples are, in texture coordinates. *)
fun blur_constants(w: PxPos, h: PxPos, radius: PxPos, to: &Register? >> Register):<!wrt> void
(* Round: the size, the width of the border and the softness of the edge; the radii; the colour of the border. *)
fun round_constants(shape: RoundRect, to: &RoundRegisters? >> RoundRegisters):<!wrt> void

(* ---- The ring of vertices ----------------------------------------------------- *)

(* The card reads the vertices of earlier draws while the next ones are written: these go behind them, and when no room
   is left there, into fresh memory from its start on. *)
stadef RING_VERTICES = 32768

macdef RING_VERTICES = 32768

(* A vertex of gfx_gpu/vertex_layout.hats: eight floats. *)
stadef VERTEX_BYTES = 32
stadef RING_BYTES = 1048576

macdef VERTEX_BYTES = 32
macdef RING_BYTES = 1048576

typedef RingUsed = [u:nat | u <= RING_VERTICES] int(u)

datatype RingRoom =
    (* behind the vertices written before *)
    | RingBehind
    (* the ring starts over *)
    | RingFresh

typedef RingPlace(n:int) = [at:nat | at + n <= RING_VERTICES] @{
    room = RingRoom,
    at = int(at)
}

(* Where count vertices go when the first used ones are taken. *)
fun ring_place{u,n:nat | u <= RING_VERTICES; n <= RING_VERTICES}(
    used: int(u),
    count: int(n)
):<> RingPlace(n)

(* ---- Clips -------------------------------------------------------------------- *)

typedef ClipEdge = [v:nat] int(v)

(* The first column and row inside, and the first ones behind. *)
typedef ClipEdges = @{
    left = ClipEdge,
    top = ClipEdge,
    right = ClipEdge,
    bottom = ClipEdge
}

fun clip_edges(clip: RenderClipBox):<> ClipEdges
