(* The surface of the tests of the Wayland window (tests/win_wl/wl_test_surface.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "os_posix/descriptor.sats"
staload "win/win.sats"
staload "win_wl/win_state.sats"
staload "win_wl/wl_descriptor.sats"
staload "win_wl/wl_link.sats"
staload "win_wl/wl_shared_memory.sats"
staload "win_wl/wl_surface.sats"
(* by its own name: a tool that does not know the order of the directories finds it too *)
staload "win_wl/surface/surf_gl_wl/surf_state.sats"
staload "win_wl/wl_test_surface.sats"

implement surface_open(link) =
    SurfaceReady(TEST_SURFACE(@{first = NoMemory(), second = NoMemory()}))

fn memory_given_up(link: !WinLink, memory: PlaceMemory):<1> void =
    case+ memory of
    | ~NoMemory() => ()
    | ~OfSize(_ | memory, _, _, _) => memory_close(link, memory)

implement surface_close(link, surface) = let
    val+ ~TEST_SURFACE(r) = surface
    val () = memory_given_up(link, r.first)
in
    memory_given_up(link, r.second)
end

(* The memory of a place is made for each frame. *)
implement surface_fit(link, surface, w, h) = ()

fun filled{w,n,i:nat | i <= n; n <= w; n <= SHARED_WORDS_MAX} .<n-i>. (
    words: &(@[uint][w]) >> _,
    n: int(n),
    i: int(i),
    colour: uint
):<!wrt> void =
    if i < n then let
        val () = words.[i] := colour
    in
        filled(words, n, i + 1, colour)
    end else
        ()

fn is_of_size(memory: !PlaceMemory, w: PxPos, h: PxPos):<> bool =
    case+ memory of
    | NoMemory() => false
    | OfSize(_ | _, _, mw, mh) => mw = w andalso mh = h

fn whole_frame(w: PxPos, h: PxPos):<> FramePart = @{x = 0, y = 0, w = w, h = h}

fn fate_name(fate: FrameFate):<> string =
    case+ fate of
    | FrameShown() => "shown"
    | FrameOfThePast() => "past"
    | FrameNotNow() => "later"

(* The memory is filled, and the frame shown from the place. *)
fn frame_drawn(
    link: !WinLink,
    memory: &PlaceMemory >> _,
    place: FramePlace,
    colour: uint
):<1> string =
    case+ memory of
    | NoMemory() => "no_memory"
    | @OfSize(size | words, c, w, h) => let
            val+ @MEMORY(_, _ | at, _, _) = words
            val () = filled(!at, c, 0, colour)
            val () = fold@(words)
            val part = whole_frame(w, h)
            val () = fold@(memory)
            var parts = @[FramePart][FRAME_PARTS] (part)
        in
            fate_name(frame_show(link, place, parts, 1))
        end

(* Memory for a frame of that size, a buffer of the place; none when there is none to have now. *)
fn memory_made{w,h:pos | w <= 8192; h <= 8192}(
    link: !WinLink,
    place: FramePlace,
    w: int(w),
    h: int(h)
):<1> PlaceMemory = let
    val (size | c) = arith_mul_bounded{8192,8192}(h, w)
    prval () = mul_pos_pos_pos(size)
in
    case+ memory_open(link, c) of
    | ~MemoryRefused() => NoMemory()
    | ~MemoryReady(words) =>
        if place_share(size | link, place, words, 0, w, h) then
            OfSize(size | words, c, w, h)
        else let
            val () = memory_close(link, words)
        in
            NoMemory()
        end
end

fn memory_for(link: !WinLink, place: FramePlace, w: PxPos, h: PxPos):<1> PlaceMemory =
    if w > 8192 then
        NoMemory()
    else if h > 8192 then
        NoMemory()
    else
        memory_made(link, place, w, h)

fn frame_sized(
    link: !WinLink,
    memory: &PlaceMemory >> _,
    place: FramePlace,
    w: PxPos,
    h: PxPos,
    colour: uint
):<1> string = let
    val () =
        if is_of_size(memory, w, h) then
            ()
        else let
            val before = memory
            val () = memory := memory_for(link, place, w, h)
        in
            memory_given_up(link, before)
        end
    val fate = frame_drawn(link, memory, place, colour)
in
    if is_of_size(memory, w, h) then
        fate
    else let
        val () = frame_later(link)
    in
        fate
    end
end

fn is_open(link: !WinLink, place: FramePlace):<> bool =
    case+ place_state(link, place) of
    | PlaceEmpty() => true
    | PlaceFree() => true
    | PlaceShown() => false

fn frame_somewhere(
    link: !WinLink,
    surface: !Surface,
    w: PxPos,
    h: PxPos,
    colour: uint
):<1> string = let
    val+ @TEST_SURFACE(s) = surface
    val fate = (
        if is_open(link, 0) then
            frame_sized(link, s.first, 0, w, h, colour)
        else if is_open(link, 1) then
            frame_sized(link, s.second, 1, w, h, colour)
        else let
            val () = frame_later(link)
        in
            "no_place"
        end
    ): string
    val () = fold@(surface)
in
    fate
end

implement test_frame(p, colour) = let
    val @(w, h) = platform_dimensions(p)
    val+ @WL_WIN(r) = p
    val fate = frame_somewhere(r.link, r.surface, w, h, colour)
    val () = fold@(p)
in
    println!("frame=", fate, " w=", w, " h=", h)
end

fun modifiers_told{i,n:nat | i <= n; n <= CARD_MODIFIERS_MAX} .<n-i>. (
    link: !WinLink,
    i: int(i),
    n: int(n)
):<1> void =
    if i < n then let
        val modifier = card_modifier(link, i)
        val () = print!(" ", modifier)
    in
        modifiers_told(link, i + 1, n)
    end else
        ()

implement test_card(p, format) = let
    val+ @WL_WIN(r) = p
    val () = (
        if card_learn(r.link, format) then let
            val device = card_device(r.link)
            val n = card_modifiers(r.link)
            val () = print!("card=", device, " modifiers=")
        in
            modifiers_told(r.link, 0, n)
        end else
            print!("card=none")
    ): void
    val () = print_newline()
in
    fold@(p)
end

(* The place no frame of one colour uses. *)
#define CARD_PLACE 3

fn card_shown{d:nat}(
    pf: FdHeld(d) | link: !WinLink,
    fd: int(d),
    w: PxPos,
    h: PxPos,
    format: uint
):<1> string = let
    val modifier = card_modifier(link, 0)
    val stride = (if w <= 8192 then 4 * w else 0): natLte(32768)
    val buffer = @{w = w, h = h, first = 64, stride = stride, format = format, modifier = modifier}
in
    if place_card(pf | link, CARD_PLACE, fd, buffer) then let
        var parts = @[FramePart][FRAME_PARTS] (whole_frame(w, h))
    in
        fate_name(frame_show(link, CARD_PLACE, parts, 1))
    end else
        "no_buffer"
end

implement test_card_frame(p, format) = let
    val @(w, h) = platform_dimensions(p)
    val+ @WL_WIN(r) = p
    val fate = (
        case+ pipe_open() of
        | ~PipeNone() => "no_pipe"
        | ~PipeOpen(from_there, to_there | read_end, write_end) => let
                val () = descriptor_close(to_there | write_end)
            in
                card_shown(from_there | r.link, read_end, w, h, format)
            end
    ): string
    val () = fold@(p)
in
    println!("card_frame=", fate, " w=", w, " h=", h)
end
