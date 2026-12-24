(* The buffers of a Wayland window as the client's state has them (win_wl/wl_client.sats): what the gate of
   the surfaces (win_wl/wl_surface.sats) is made of. Pure. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_surface.sats"
staload "win_wl/wl_wire.sats"

(* Where the pixels of a buffer lie in its pool: rows of stride bytes from the byte at on. *)
typedef PoolSpan = @{
    at = natLte(I32_MAX),
    stride = natLte(I32_MAX),
    size = Size
}

(* A buffer over a part of the pool stands at the place from now on, instead of the one before; false when
   there was no room, or the one before is still shown. *)
fun row_from_pool(
    r: &Client >> _,
    place: FramePlace,
    pool: ObjectOr0(K_wl_shm_pool),
    span: PoolSpan
):<!wrt> bool

(* A buffer of the graphics card, of one plane. *)
typedef CardSpan = @{
    at = natLte(I32_MAX),
    stride = natLte(I32_MAX),
    size = Size,
    format = Word,
    modifier = Modifier
}

(* The same of a buffer whose descriptor goes out with the bytes that wait. *)
fun row_from_card(r: &Client >> _, place: FramePlace, span: CardSpan):<!wrt> bool
fun row_clear(r: &Client >> _, place: FramePlace):<!wrt> void

fun row_state(r: &Client, place: FramePlace):<> PlaceState

(* The buffer at the place becomes what the window shows; the first n parts are where it differs from the one
   shown before. *)
fun row_show{n:nat | n <= FRAME_PARTS}(
    r: &Client >> _,
    place: FramePlace,
    parts: &(@[FramePart][FRAME_PARTS]),
    n: int(n)
):<!wrt> FrameFate
(* No frame can be shown now: the program is told to draw when what it waits for has come. *)
fun row_later(r: &Client >> _):<!wrt> void
(* The last one waited for memory, and none was shown since. *)
fun row_is_retried(r: &Client):<> bool
