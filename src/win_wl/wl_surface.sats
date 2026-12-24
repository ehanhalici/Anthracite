(* The gate between the Wayland window and the directory that draws in it (src/surf_cpu_wl, src/surf_gl_wl).

   The window is shown from buffers at FRAME_PLACES places. A place has its number for as long as the window is
   open, so the surface keeps what it knows of each buffer (its memory, the age of the pixels in it) by that
   number. A frame goes like this:

     1. a place whose place_state is PlaceFree, or PlaceEmpty, is chosen; without one, frame_later;
     2. a buffer of the size of the frame is put there, when the one there is of another size (place_share for
        shared memory, place_card for a buffer of the graphics card);
     3. what it lacks is drawn into it;
     4. frame_show, with the parts where it differs from the frame shown before.

   A frame that is not shown is never lost: the window tells the program to draw again (KindExpose) as soon as
   one can be. No call waits but card_learn.

   The surface's own state (surf_state.sats) is made of these types, and the window holds it: what opens and
   closes the surface is therefore in win_wl/win_state.sats. *)
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "os_posix/descriptor.sats"
staload "win_wl/wl_link.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_shared_memory.sats"

(* The connection of the window, by a name of this file: a surface imports nothing else of the window. *)
vtypedef WindowLink = WinLink

(* ---- Places ---- *)

stadef FRAME_PLACES = 4

macdef FRAME_PLACES = 4

typedef FramePlace = natLt(FRAME_PLACES)

datatype PlaceState =
    (* no buffer is there *)
    | PlaceEmpty
    (* one is, and it can be drawn into *)
    | PlaceFree
    (* the compositor reads it: nothing may be drawn into it, and no other can be put there *)
    | PlaceShown

fun place_state(link: !WinLink, place: FramePlace):<> PlaceState
(* The buffer there is given up; the memory under it is the surface's own to close. *)
fun place_clear(link: !WinLink, place: FramePlace):<!wrt> void

(* ---- Shared memory ---- *)

(* The most words one memory has: as many bytes as the protocol counts. *)
stadef MEMORY_WORDS_MAX = SHARED_WORDS_MAX

(* What the compositor knows the memory by. *)
typedef MemoryName = ObjectOr0(K_wl_shm_pool)

(* w words the compositor can read too, 0 at first: a pixel is 0xAARRGGBB, and its alpha counts as 255. They
   can be read and written at any time; those of a place that is PlaceShown are not to be written. *)
datavtype Memory(w:int) =
    {l:addr} MEMORY(w) of (array_v(uint, l, w), MappingHeld(l, w) | ptr(l), int(w), MemoryName)

datavtype MemoryOpening(w:int) =
    | MemoryReady(w) of Memory(w)
    (* the system has none to give, or the connection takes nothing now: another time it may *)
    | MemoryRefused(w) of ()

fun memory_open{w:pos | w <= SHARED_WORDS_MAX}(link: !WinLink, words: int(w)):<1> MemoryOpening(w)
(* The buffers over it can still be shown; the surface just has no more to do with it. *)
fun memory_close{w:pos | w <= SHARED_WORDS_MAX}(link: !WinLink, memory: Memory(w)):<1> void

(* h rows of w words, one after the other from the word numbered first on, are a buffer at the place from now
   on. False when it could not be put there now (frame_later). *)
fun place_share
    {c:pos | c <= SHARED_WORDS_MAX}
    {f:nat; w,h,n:pos | w <= PX_MAX; h <= PX_MAX; f + n <= c}
(
    size: MUL(h, w, n) | link: !WinLink,
    place: FramePlace,
    memory: !Memory(c),
    first: int(f),
    w: int(w),
    h: int(h)
):<!wrt> bool

(* ---- Buffers of the graphics card ---- *)

(* A 64-bit number, as the kernel tells devices and modifiers. *)
typedef Wide = ullint

(* What the compositor can read of the card's formats, for the format of that name (fourcc); false when it
   reads none, or does not say so. It is asked once, in surface_open, and waited for. *)
fun card_learn(link: !WinLink, format: uint):<1> bool
(* After card_learn: the device it draws with (its dev_t), and how many modifiers a buffer of the format may
   have, the best first. *)
fun card_device(link: !WinLink):<> Wide

stadef CARD_MODIFIERS_MAX = 64

macdef CARD_MODIFIERS_MAX = 64

fun card_modifiers(link: !WinLink):<> natLte(CARD_MODIFIERS_MAX)
fun card_modifier(link: !WinLink, i: natLt(CARD_MODIFIERS_MAX)):<> Wide

(* A buffer of one plane: its rows are stride bytes long and begin at the byte numbered first. *)
typedef CardBuffer = @{
    w = PxPos,
    h = PxPos,
    first = natLte(I32_MAX),
    stride = natLte(I32_MAX),
    format = uint,
    modifier = Wide
}

(* The buffer behind the descriptor (a dmabuf) is at the place from now on. The descriptor is given away: it
   goes to the compositor and is closed here. False when it could not be put there now. A compositor that
   cannot read it after all ends the connection, which is logged. *)
fun place_card{d:nat}(
    pf: FdHeld(d) | link: !WinLink,
    place: FramePlace,
    fd: int(d),
    buffer: CardBuffer
):<!wrt> bool

(* ---- A frame ---- *)

(* A part of a frame in its pixels, from the top left on; an empty one is none. *)
typedef FramePart = @{
    x = PxNat,
    y = PxNat,
    w = PxNat,
    h = PxNat
}

(* The parts of one frame that are told apart: more of them are told as one that holds them. *)
stadef FRAME_PARTS = 16

macdef FRAME_PARTS = 16

datatype FrameFate =
    | FrameShown
    (* The window is to have another size by now: a KindResize and a KindExpose bring the next frame. *)
    | FrameOfThePast
    (* The compositor did not take what was written before, or reads the buffer still: a KindExpose brings
       the next frame. *)
    | FrameNotNow

(* The buffer at the place becomes what the window shows; the first n parts are where it differs from the one
   shown before. A size the compositor asked for is answered with the first frame that has it. *)
fun frame_show{n:nat | n <= FRAME_PARTS}(
    link: !WinLink,
    place: FramePlace,
    parts: &(@[FramePart][FRAME_PARTS]),
    n: int(n)
):<!wrt> FrameFate
(* No frame can be shown now: the program is told to draw (KindExpose) when the socket has taken what was
   written, or, where that was not in the way, when the compositor gives something back. Where it has nothing
   to give back but the frame on the screen, there was no memory to have: the program is told to draw after a
   pause, a longer one each time. *)
fun frame_later(link: !WinLink):<!wrt> void
(* Such a pause was made, and no frame shown since: that there is no memory is in the log already. *)
fun frame_is_retried(link: !WinLink):<> bool
