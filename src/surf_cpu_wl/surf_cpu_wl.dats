(* Drawing with the processor in a Wayland window. The frame goes from where it lies (gfx_cpu/frame_out.sats)
   into memory the compositor reads too, at a place the compositor does not read now (win_wl/wl_surface.sats).

   Two sets of rows are kept apart. What is copied is what changed since the drawing that the buffer at that
   place holds: it was filled some frames ago. What the compositor is told is what changed since the frame that
   the window shows, whichever place that one is at.

   The gate of the window works on its connection, whose type has no name outside src/win_wl: the functions
   here take the window, and open it where they call the gate. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "win/win.sats"
staload "win_wl/win_state.sats"
staload "win_wl/wl_surface.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "gfx_cpu/frame_out.sats"
staload "surf_cpu_wl/surf_state.sats"
staload "surf_cpu_wl/frame_places.sats"

(* ---- The surface ---- *)

vtypedef Places(n:int) = list_vt(PlaceKept, n)

implement surface_open(link) = let
    val places = list_vt_cons(KeptNothing(), list_vt_nil())
    val places = list_vt_cons(KeptNothing(), places)
    val places = list_vt_cons(KeptNothing(), places)
    val places = list_vt_cons(KeptNothing(), places)
in
    SurfaceReady(CPU_SURFACE(places))
end

fun places_closed{link:vtype}{n:nat} .<n>. (
    link: !link,
    places: Places(n),
    close: (!link, PlaceKept) -<fun1> void
):<1> void =
    case+ places of
    | ~list_vt_nil() => ()
    | ~list_vt_cons(kept, rest) => let
            val () = close(link, kept)
        in
            places_closed(link, rest, close)
        end

(* The buffers over the memory go with the connection, which ends next. *)
implement surface_close(link, surface) = let
    val+ ~CPU_SURFACE(places) = surface
in
    places_closed(
        link,
        places,
        lam (link, kept) =<fun1> case+ kept of
        | ~KeptNothing() => ()
        | ~KeptRoom(memory, _) => memory_close(link, memory)
        | ~KeptFrame(_ | memory, _, _, _, _) => memory_close(link, memory)
    )
end

(* Nothing is made ahead: a frame is drawn beside the buffers, and rend_present finds one of its size. *)
implement surface_fit(link, surface, w, h) = ()

(* ---- The renderer ---- *)

fn drawing_forgotten(kept: !PlaceKept):<!wrt> void =
    case+ kept of
    | KeptNothing() => ()
    | KeptRoom(_, _) => ()
    | @KeptFrame(size | _, _, _, _, age) => let
            val () = age := frame_age_none()
        in
            fold@(kept)
        end

fun drawings_forgotten{n:nat} .<n>. (places: !Places(n)):<!wrt> void =
    case+ places of
    | list_vt_nil() => ()
    | list_vt_cons(kept, rest) => let
            val () = drawing_forgotten(kept)
        in
            drawings_forgotten(rest)
        end

(* A new renderer counts its drawings from the start: the ages of the one before mean nothing to it. *)
implement rend_open(p) = let
    val+ @WL_WIN(window) = p
    val+ CPU_SURFACE(places) = window.surface
    val () = drawings_forgotten(places)
    prval () = fold@(p)
in
    RendReady(render_over())
end

(* ---- What the places keep ---- *)

fn worth_of(kept: !PlaceKept, w: PxPos, h: PxPos):<> PlaceWorth =
    case+ kept of
    | KeptNothing() => @{age = frame_age_none(), words = 0}
    | KeptRoom(_, c) => @{age = frame_age_none(), words = c}
    | KeptFrame(_ | _, c, had_w, had_h, age) =>
        if had_w = w andalso had_h = h then
            @{age = age, words = c}
        else
            @{age = frame_age_none(), words = c}

fun worth_at{n,i:nat | i < n} .<n>. (
    places: !Places(n),
    i: int(i),
    w: PxPos,
    h: PxPos
):<> PlaceWorth = let
    val+ list_vt_cons(kept, rest) = places
in
    if i = 0 then
        worth_of(kept, w, h)
    else
        worth_at(rest, i - 1, w, h)
end

fn place_worth(p: !Plat, place: FramePlace, w: PxPos, h: PxPos):<> PlaceWorth = let
    val+ @WL_WIN(window) = p
    val+ CPU_SURFACE(places) = window.surface
    val worth = worth_at(places, place, w, h)
    prval () = fold@(p)
in
    worth
end

fun exchange_at{n,i:nat | i < n} .<n>. (
    places: !Places(n),
    i: int(i),
    kept: PlaceKept
):<!wrt> PlaceKept = let
    val+ @list_vt_cons(here, rest) = places
in
    if i = 0 then let
        val before = here
        val () = here := kept
        prval () = fold@(places)
    in
        before
    end else let
        val before = exchange_at(rest, i - 1, kept)
        prval () = fold@(places)
    in
        before
    end
end

(* What the place kept; it keeps the other from now on. *)
fn place_exchange(p: !Plat, place: FramePlace, kept: PlaceKept):<!wrt> PlaceKept = let
    val+ @WL_WIN(window) = p
    val+ @CPU_SURFACE(places) = window.surface
    val before = exchange_at(places, place, kept)
    prval () = fold@(window.surface)
    prval () = fold@(p)
in
    before
end

fn memory_left{c:pos | c <= FRAME_WORDS_MAX}(p: !Plat, memory: Memory(c)):<1> void = let
    val+ @WL_WIN(window) = p
    val () = memory_close(window.link, memory)
in
    fold@(p)
end

(* The place keeps the other from now on, and what it kept is of no more use. *)
fn place_put(p: !Plat, place: FramePlace, kept: PlaceKept):<1> void =
    case+ place_exchange(p, place, kept) of
    | ~KeptNothing() => ()
    | ~KeptRoom(memory, _) => memory_left(p, memory)
    | ~KeptFrame(_ | memory, _, _, _, _) => memory_left(p, memory)

(* ---- The place of a frame ---- *)

fn is_open(p: !Plat, place: FramePlace):<> bool = let
    val+ @WL_WIN(window) = p
    val state = place_state(window.link, place)
    prval () = fold@(p)
in
    case+ state of
    | PlaceEmpty() => true
    | PlaceFree() => true
    | PlaceShown() => false
end

(* The place that the least is to be copied into, of those from i on and the best one before them;
   FRAME_PLACES when the compositor reads them all. *)
fun place_chosen{i:nat | i <= FRAME_PLACES} .<FRAME_PLACES-i>. (
    p: !Plat,
    w: PxPos,
    h: PxPos,
    i: int(i),
    best: natLte(FRAME_PLACES),
    worth: PlaceWorth
):<> natLte(FRAME_PLACES) =
    if i >= FRAME_PLACES then
        best
    else if ~is_open(p, i) then
        place_chosen(p, w, h, i + 1, best, worth)
    else let
        val here = place_worth(p, i, w, h)
    in
        if best < FRAME_PLACES andalso ~is_worth_more(here, worth) then
            place_chosen(p, w, h, i + 1, best, worth)
        else
            place_chosen(p, w, h, i + 1, i, here)
    end

fn asked_later(p: !Plat):<!wrt> void = let
    val+ @WL_WIN(window) = p
    val () = frame_later(window.link)
in
    fold@(p)
end

(* ---- The buffer there ---- *)

(* The place, for a frame of h rows of w pixels. *)
datavtype PlaceRoom(w:int,h:int) =
    (* its buffer has that size, and the frame as it was at the age *)
    | {c,n:pos | n <= c; c <= FRAME_WORDS_MAX} RoomReady(w, h) of (
          MUL(h, w, n) | Memory(c),
          int(c),
          AgeOfFrame
      )
    (* there can be no such buffer now *)
    | RoomNotNow(w, h) of PlaceKept

fn room_shared{c,w,h,n:pos | c <= FRAME_WORDS_MAX; w <= PX_MAX; h <= PX_MAX; n <= c}(
    size: MUL(h, w, n) | p: !Plat,
    place: FramePlace,
    memory: Memory(c),
    c: int(c),
    w: int(w),
    h: int(h)
):<!wrt> PlaceRoom(w, h) = let
    val+ @WL_WIN(window) = p
    val there = place_share(size | window.link, place, memory, 0, w, h)
    prval () = fold@(p)
in
    if there then
        RoomReady(size | memory, c, frame_age_none())
    else
        RoomNotNow(KeptRoom(memory, c))
end

(* New memory, where had words were too few. *)
fn room_new{w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= FRAME_WORDS_MAX}{c:nat}(
    size: MUL(h, w, n) | p: !Plat,
    place: FramePlace,
    had: int(c),
    w: int(w),
    h: int(h),
    n: int(n)
):<1> PlaceRoom(w, h) = let
    val words = words_given(n, had)
    val+ @WL_WIN(window) = p
    val opening = memory_open(window.link, words)
    prval () = fold@(p)
in
    case+ opening of
    | ~MemoryReady(memory) => room_shared(size | p, place, memory, words, w, h)
    | ~MemoryRefused() => let
            val () =
                println!("event=frame_memory status=refused words=", words, " fallback=later_frame")
        in
            RoomNotNow(KeptNothing())
        end
end

fn room_over
    {c:pos | c <= FRAME_WORDS_MAX}
    {w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= FRAME_WORDS_MAX}
(
    size: MUL(h, w, n) | p: !Plat,
    place: FramePlace,
    memory: Memory(c),
    c: int(c),
    w: int(w),
    h: int(h),
    n: int(n)
):<1> PlaceRoom(w, h) =
    if n <= c then
        room_shared(size | p, place, memory, c, w, h)
    else let
        val () = memory_left(p, memory)
    in
        room_new(size | p, place, c, w, h, n)
    end

fn room_for{w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= FRAME_WORDS_MAX}(
    size: MUL(h, w, n) | p: !Plat,
    place: FramePlace,
    kept: PlaceKept,
    w: int(w),
    h: int(h),
    n: int(n)
):<1> PlaceRoom(w, h) =
    case+ kept of
    | ~KeptNothing() => room_new(size | p, place, 0, w, h, n)
    | ~KeptRoom(memory, c) => room_over(size | p, place, memory, c, w, h, n)
    | ~KeptFrame(had | memory, c, had_w, had_h, age) =>
        if had_w <> w then
            room_over(size | p, place, memory, c, w, h, n)
        else if had_h <> h then
            room_over(size | p, place, memory, c, w, h, n)
        else
            RoomReady(had | memory, c, age)

(* ---- What is copied ---- *)

fun words_copied{c,d:int}{b,e:nat | b <= e; e <= c; e <= d; e <= FRAME_WORDS_MAX} .<e-b>. (
    from: &(@[uint][c]),
    into: &(@[uint][d]) >> _,
    b: int(b),
    e: int(e)
):<!wrt> void =
    if b < e then let
        val () = array_set_at_gint<uint>(into, b, array_get_at_gint<uint>(from, b))
    in
        words_copied(from, into, b + 1, e)
    end else
        ()

fn run_copied
    {c,d:int}
    {w,h,n:nat | w <= PX_MAX; n <= c; n <= d; n <= FRAME_WORDS_MAX}
    {y0,y1:nat | y0 <= y1; y1 <= h}
(
    size: MUL(h, w, n) | from: &(@[uint][c]),
    into: &(@[uint][d]) >> _,
    w: int(w),
    y0: int(y0),
    y1: int(y1)
):<!wrt> void = let
    val (before | b) = frame_row(size | y0, w)
    val (all | e) = frame_row(size | y1, w)
    prval run = mul_make{y1 - y0,w}()
    prval () = mul_nat_nat_nat(run)
    prval () = mul_isfun(mul_distribute2(before, run), all)
in
    words_copied(from, into, b, e)
end

(* The rows of the frame from y on that changed after the age go into the buffer, which has it as it was then. *)
fun rows_copied
    {l:addr}
    {c,d:int}
    {w,h,n:nat | w <= PX_MAX; n <= c; n <= d; n <= FRAME_WORDS_MAX}
    {y:nat | y <= h}
    .<h-y>.
(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    frame: Frame(l, w, h),
    into: &(@[uint][d]) >> _,
    after: AgeOfFrame,
    y: int(y)
):<!wrt> void = let
    val run = frame_changed(r, y, after)
    val y0 = run.first
    val y1 = run.last
in
    if y0 < y1 then let
        val () = run_copied(size | !(frame.pixels), into, frame.w, y0, y1)
    in
        rows_copied(size, pixels | r, frame, into, after, y1)
    end else
        ()
end

(* ---- What is told ---- *)

(* The parts of the frame from row y on that changed after the age, after the n there are, of which the last one
   begins at row s: how many there are then. *)
fun parts_found
    {l:addr}
    {c,h:int | h <= PX_MAX}
    {s,y:nat | s <= y; y <= h}
    {n:nat | n <= FRAME_PARTS}
    .<h-y>.
(
    r: !RendLent(l, c, h),
    w: PxPos,
    after: AgeOfFrame,
    parts: &(@[FramePart][FRAME_PARTS]) >> _,
    n: int(n),
    s: int(s),
    y: int(y)
):<!wrt> natLte(FRAME_PARTS) = let
    val run = frame_changed(r, y, after)
    val y0 = run.first
    val y1 = run.last
in
    if y0 < y1 then let
        val @(n, s) = rows_told(parts, n, s, w, y0, y1)
    in
        parts_found(r, w, after, parts, n, s, y1)
    end else
        n
end

(* The window shows the buffer at the place, which has the frame. When it cannot now, the frame shown before
   stays the one that later parts are told from. *)
fn buffer_shown{l:addr}{c,h:int | 0 <= h; h <= PX_MAX}(
    r: !RendLent(l, c, h),
    p: !Plat,
    place: FramePlace,
    w: PxPos
):<!wrt> void = let
    val nothing = @{x = 0, y = 0, w = 0, h = 0}: FramePart
    var parts = @[FramePart][FRAME_PARTS] (nothing)
    val n = parts_found(r, w, frame_presented_age(r), parts, 0, 0, 0)
    val+ @WL_WIN(window) = p
    val fate = frame_show(window.link, place, parts, n)
    prval () = fold@(p)
in
    case+ fate of
    | FrameShown() => frame_presented(r)
    | FrameOfThePast() => ()
    | FrameNotNow() => ()
end

(* ---- The frame ---- *)

(* The frame that is lent, by way of the place: what the place keeps then. *)
fn frame_through{l:addr}{c,w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= c; n <= FRAME_WORDS_MAX}(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    p: !Plat,
    place: FramePlace,
    kept: PlaceKept,
    frame: Frame(l, w, h)
):<1> PlaceKept = let
    val (all | n) = frame_row(size | frame.h, frame.w)
    prval () = mul_isfun(all, size)
in
    case+ room_for(size | p, place, kept, frame.w, frame.h, n) of
    | ~RoomNotNow(kept) => let
            val () = asked_later(p)
        in
            kept
        end
    | ~RoomReady(had | memory, c, age) => let
            prval () = mul_isfun(had, size)
            val+ @MEMORY(_, _ | at, _, _) = memory
            val () = rows_copied(size, pixels | r, frame, !at, age, 0)
            prval () = fold@(memory)
            val () = buffer_shown(r, p, place, frame.w)
        in
            KeptFrame(had | memory, c, frame.w, frame.h, frame_age(r))
        end
end

(* A frame that the window shows as it is costs nothing. One with fewer rows than the window, which has more
   pixels than a frame may (gfx_cpu/frame_out.sats; logged when it was made), is none of the window's: it would
   be refused and asked for over and over. *)
fn frame_out{l:addr}{c,w,h,n:pos | w <= PX_MAX; h <= PX_MAX; n <= c; n <= FRAME_WORDS_MAX}(
    size: MUL(h, w, n), pixels: !array_v(uint, l, c) | r: !RendLent(l, c, h),
    p: !Plat,
    frame: Frame(l, w, h)
):<1> void = let
    val run = frame_changed(r, 0, frame_presented_age(r))
    val @(_, window_h) = platform_dimensions(p)
in
    if run.first = run.last then
        ()
    else if frame.h < window_h then
        ()
    else let
        val nothing = @{age = frame_age_none(), words = 0}: PlaceWorth
        val place = place_chosen(p, frame.w, frame.h, 0, FRAME_PLACES, nothing)
    in
        if place < FRAME_PLACES then let
            val kept = place_exchange(p, place, KeptNothing())
            val kept = frame_through(size, pixels | r, p, place, kept, frame)
        in
            place_put(p, place, kept)
        end else
            asked_later(p)
    end
end

implement rend_present(r, p) = let
    val (size, pixels | frame) = frame_lend(r)
    val () = frame_out(size, pixels | r, p, frame)
in
    frame_return(pixels | r)
end
