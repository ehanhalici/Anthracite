(* The runner of tests/win_win32/verify_w32_window.py: a window of Windows drawn in by the processor, which does what the
   numbers on its standard input ask, two for each step (what, and with what), and tells what came of it in lines, the last
   of them "done". The verifier looks at the window from outside, types and points at it.

   1 k     draws a frame of k rectangles and shows it; each is five numbers more: x, y, width, height and the
           colour 0xRRGGBB
   2 ms    waits for news, at most that long, and tells the events there are, one a line
   3 _     ends
   4 which offers a selection, 0 the clipboard and 1 the primary one, with the text of step 7
   5 which asks for a selection
   6 k     draws k frames, each another colour
   7 n     the text this program offers: n bytes, a number for each
   8 _     tells how many GDI and USER objects the process has, and the greatest place in the table of handles that one
           of 32 new contexts gets: it grows when objects are left behind, also where Windows' count is not kept (Wine)
   9 ms    waits that long and counts how often it was woken, and by what
   10 _    gives the window a wake, sets it, and tells what two waits answer
   11 _    gives the window a wake that breaks, and tells what two waits answer
   12 _    asks the window to stop
   13 m    puts the message m into the queue of the window, with two numbers more: its w and its l
   14 m    sends the message m, with its w and its l, and tells what the window answered
   15 w    gives the window another size, from outside its client area: w and one number more, the height
   16 k    draws k frames, each in a window of another size
   17 w    tells the window it is on a screen of 144 dots an inch now, where it is to be w wide and one number more high *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "flag.sats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "foundation/instant.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win_win32/w32_message.sats"
staload "win_win32/w32_proc.sats"
staload "win_win32/w32_surface.sats"
staload "win_win32/window_c.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "gfx/present.sats"
staload "win_win32/gui_airlock.sats"
#include "support/test_window.hats"

#define END 3

(* The next number of the standard input; END when there is none. *)
fn number_read(): Int = let
    var n: int?
in
    if fileref_load_int(stdin_ref, n) then let
        prval () = opt_unsome(n)
        val v = airlock_int(n)
        prval () = topize(n)
    in
        v
    end else let
        prval () = opt_unnone(n)
    in
        END
    end
end

(* A place or an extent of a rectangle: the verifier writes none outside the range. *)
fn side_read(): natLte(100000) = let
    val v = number_read()
in
    if v < 0 then
        0
    else if v > 100000 then
        100000
    else
        v
end

(* ---- Frames ---- *)

fun rects_drawn{k:nat} .<k>. (r: !Rend, left: int(k)): void =
    if left > 0 then let
        val x = side_read()
        val y = side_read()
        val w = side_read()
        val h = side_read()
        val color = (g0int2uint_int_uint(number_read()) << 8) lor 0xFFu
        val () = rend_rect(r, x, y, w, h, color)
    in
        rects_drawn(r, left - 1)
    end else
        ()

fn frame_shown(p: !Plat, r: !Rend, k: Int): void = let
    val @(w, h) = platform_dimensions(p)
    val () = rend_begin(r, w, h)
    val () = if k > 0 then rects_drawn(r, k) else ()
    val () = rend_flush(r)
    val () = test_presented(r, p)
in
    println!("frame w=", w, " h=", h)
end

fun frames_shown{k:nat} .<k>. (p: !Plat, r: !Rend, left: int(k)): void =
    if left > 0 then let
        val @(w, h) = platform_dimensions(p)
        val () = rend_begin(r, w, h)
        val shade = g0int2uint_int_uint(g0int_mod_int(left, 200)) << 8
        val () = rend_rect(r, 0, 0, w, h, shade lor 0xFFu)
        val () = rend_flush(r)
        val () = test_presented(r, p)
    in
        frames_shown(p, r, left - 1)
    end else
        ()

(* ---- Messages ---- *)

fn wide_of_int(v: Int): llint = g0int2int_int_llint(v)

fn posted(p: !Plat, message: Int): void = let
    val w = number_read()
    val l = number_read()
    val w = g0int2uint_llint_ullint(wide_of_int(w))
    val _ = PostMessageW(w32_window(p), g0int2uint_int_uint(message), w, wide_of_int(l))
in
end

fn sent(p: !Plat, message: Int): void = let
    val w = number_read()
    val l = number_read()
    val w = g0int2uint_llint_ullint(wide_of_int(w))
    val answer = SendMessageW(w32_window(p), g0int2uint_int_uint(message), w, wide_of_int(l))
in
    println!("answer=", answer)
end

fn sized(p: !Plat, w: Int, h: Int): void = let
    val _ = SetWindowPos(w32_window(p), the_null_ptr, 0, 0, w, h, PLACE_KEPT)
in
end

(* ---- Events ---- *)

fn kind_name(kind: EvKind): string =
    case+ kind of
    | KindNone() => "none"
    | KindClose() => "close"
    | KindResize() => "resize"
    | KindExpose() => "expose"
    | KindKey() => "key"
    | KindDown() => "down"
    | KindUp() => "up"
    | KindMotion() => "motion"
    | KindWheel() => "wheel"
    | KindSelReq() => "sel_request"
    | KindSelNotify() => "sel_told"
    | KindSelClear() => "sel_lost"
    | KindSystem() => "system"

fn button_name(button: ButtonRead): string =
    case+ button of
    | ReadLeft() => "left"
    | ReadMiddle() => "middle"
    | ReadRight() => "right"
    | ReadWheelUp() => "wheel_up"
    | ReadWheelDown() => "wheel_down"
    | ReadNoButton() => "none"

fun bytes_told{m,n,i:nat | i <= n; n <= m; m <= SZ_MAX} .<n-i>. (
    b: !BufN(m),
    n: int(n),
    i: int(i)
): void =
    if i < n then let
        val () = print!(bufn_get(b, i), ".")
    in
        bytes_told(b, n, i + 1)
    end else
        ()

fn flag(b: bool): int = if b then 1 else 0

fn key_told(p: !Plat): void = let
    val @(text, n) = plat_key_text(p)
    val () = print!(" text=")
    val () = if n > 0 then bytes_told(text, n, 0) else ()
in
    bufn_free(text)
end

#define PASTE_ROOM 4194304

fn paste_told(p: !Plat): void = let
    val b = bufn_make(PASTE_ROOM)
    val n = plat_read(p, b, PASTE_ROOM)
    val () = print!(" bytes=", n, " text=")
    val () = bytes_told(b, n, 0)
in
    bufn_free(b)
end

fn size_taken(p: !Plat, w: PxRead, h: PxRead): void =
    if w > 0 then
        (if h > 0 then plat_set_wh(p, w, h) else ())
    else
        ()

(* The sizes there are, and nothing told of them. *)
fun sizes_taken{k:nat} .<k>. (p: !Plat, left: int(k)): void =
    if left = 0 then
        ()
    else if plat_pending(p) = 0 then
        ()
    else let
        val ev = plat_next(p)
        val () =
            if is_kind_ev(ev.kind, KindResize()) then
                size_taken(p, ev.x, ev.y)
            else
                ()
    in
        sizes_taken(p, left - 1)
    end

fn event_told(p: !Plat, offered: !Buf): bool = let
    val ev = plat_next(p)
    val () = print!("event=", kind_name(ev.kind), " x=", ev.x, " y=", ev.y)
    val () = print!(" button=", button_name(ev.button))
    val () = print!(" mods=", flag(ev.mods.ctrl), flag(ev.mods.shift), flag(ev.mods.alt))
    val () = print!(" key=", ev.key, " letter=", ev.letter)
    val () = (
        case+ ev.kind of
        | KindKey() => key_told(p)
        | KindSelNotify() => paste_told(p)
        | KindSelReq() => plat_reply(p, plat_request(p), offered)
        | KindResize() => size_taken(p, ev.x, ev.y)
        | KindNone() => ()
        | KindClose() => ()
        | KindExpose() => ()
        | KindDown() => ()
        | KindUp() => ()
        | KindMotion() => ()
        | KindWheel() => ()
        | KindSelClear() => ()
        | KindSystem() => ()
    ): void
    val () = println!()
in
    true
end

fun events_told{k:nat} .<k>. (p: !Plat, offered: !Buf, left: int(k)): void =
    if left = 0 then
        ()
    else if plat_pending(p) = 0 then
        ()
    else if event_told(p, offered) then
        events_told(p, offered, left - 1)
    else
        ()

(* The size is taken from the events, as the program does. *)
fun sizes_shown{k:nat} .<k>. (p: !Plat, r: !Rend, left: int(k)): void =
    if left > 0 then let
        val () = sized(p, 700 + 3 * airlock_int(left mod 100), 500 + 2 * airlock_int(left mod 90))
        val () = sizes_taken(p, 1000)
        val () = frames_shown(p, r, 1)
    in
        sizes_shown(p, r, left - 1)
    end else
        ()

fn waited(p: !Plat, ms: Int): Int = if ms >= ~1 then plat_wait(p, ms) else 0

(* ---- What is left behind ---- *)

(* A handle of Windows has its place in the table in its lower half. *)
fn place_of(handle: ptr): Half = let
    var word: PointerWord
    val () = word.Alignment := 0ull
    val () = word.Buffer := handle
in
    (halves_in(word.Alignment)).low
end

fun contexts_made{k:nat | k <= 32} .<k>. (made: &(@[ptr][32]), left: int(k), greatest: Half): Half =
    if left = 0 then
        greatest
    else let
        val context = CreateCompatibleDC(the_null_ptr)
        val () = made.[left - 1] := context
        val place = place_of(context)
    in
        contexts_made(made, left - 1, if place > greatest then place else greatest)
    end

fun contexts_let_go{k:nat | k <= 32} .<k>. (made: &(@[ptr][32]), left: int(k)): void =
    if left > 0 then let
        val _ = DeleteDC(made.[left - 1])
    in
        contexts_let_go(made, left - 1)
    end else
        ()

fn greatest_place(): Half = let
    var made = @[ptr][32] (the_null_ptr)
    val greatest = contexts_made(made, 32, 0)
    val () = contexts_let_go(made, 32)
in
    greatest
end

fn objects_told(): void = let
    val process = GetCurrentProcess()
    val gdi = GetGuiResources(process, GR_GDIOBJECTS)
    val user = GetGuiResources(process, GR_USEROBJECTS)
in
    println!("gdi=", gdi, " user=", user, " top=", greatest_place())
end

(* ---- Another screen ---- *)

fn screen_changed(p: !Plat, w: Int, h: Int): void = let
    var place: Rect
    val () = place.left := 20
    val () = place.top := 40
    val () = place.right := 20 + w
    val () = place.bottom := 40 + h
    var word: PointerWord
    val () = word.Alignment := 0ull
    val () = word.Buffer := addr@ place
    val dots = 144ull + 144ull * 65536ull
    val answer = SendMessageOf(w32_window(p), 0x02E0u, dots, word.Alignment)
in
    println!("answer=", answer)
end

(* ---- Waiting ---- *)

(* Milliseconds since Windows started. *)
fn tick_now(): Int = airlock_int(g0uint2int_uint_int(tick_count()))

(* How often a wait ended before the time was over: 0 of a window that has nothing to do. *)
fun woken{k:nat} .<k>. (p: !Plat, until: Int, left: int(k), times: Nat): Nat = let
    val rest = until - tick_now()
in
    if left = 0 then
        times
    else if rest <= 0 then
        times
    else let
        val n = waited(p, rest)
    in
        if n = 0 then
            woken(p, until, left - 1, times)
        else let
            val _ = plat_pending(p)
        in
            woken(p, until, left - 1, times + 1)
        end
    end
end

fn idle_told(p: !Plat, ms: Int): void = let
    val until = tick_now() + ms
    val times = woken(p, until, 100000, 0)
in
    println!("idle woken=", times)
end

fn wake_told(p: !Plat): void = let
    val event = CreateEventW(the_null_ptr, 1, 0, the_null_ptr)
    val before = (plat_also_wake(p, event); waited(p, 0))
    val _ = SetEvent(event)
    val after = waited(p, 5000)
    val _ = ResetEvent(event)
    val again = waited(p, 0)
in
    println!("wake before=", before, " set=", after, " reset=", again)
end

(* A handle that was closed is one no wait can take. *)
fn broken_wake_told(p: !Plat): void = let
    val event = CreateEventW(the_null_ptr, 1, 0, the_null_ptr)
    val () = plat_also_wake(p, event)
    val _ = CloseHandle(event)
    val first = waited(p, 50)
    val second = waited(p, 50)
in
    println!("broken first=", first, " second=", second)
end

(* ---- The steps ---- *)

fn selection_of(n: Int): Selection = if n = 0 then SelClipboard() else SelPrimary()

fun text_read{k:nat} .<k>. (text: &Buf >> _, left: int(k)): void =
    if left > 0 then let
        val v = number_read()
        val () =
            if v >= 0 then
                (if v < 256 then buf_push(text, v) else ())
            else
                ()
    in
        text_read(text, left - 1)
    end else
        ()

fn step(p: !Plat, r: !Rend, offered: &Buf >> _, what: Int, n: Int): void =
    if what = 1 then
        frame_shown(p, r, n)
    else if what = 2 then let
        val _ = waited(p, n)
    in
        events_told(p, offered, 100000)
    end else if what = 4 then let
        val () = plat_own(p, selection_of(n))
    in
        println!("owns=", flag(plat_owns(p, selection_of(n))))
    end else if what = 5 then
        plat_paste(p, selection_of(n))
    else if what = 6 then
        (if n > 0 then frames_shown(p, r, n) else ())
    else if what = 7 then let
        val () = buf_clear(offered)
    in
        if n > 0 then text_read(offered, n) else ()
    end else if what = 8 then
        objects_told()
    else if what = 9 then
        idle_told(p, n)
    else if what = 10 then
        wake_told(p)
    else if what = 11 then
        broken_wake_told(p)
    else if what = 12 then
        plat_stop(p)
    else if what = 13 then
        posted(p, n)
    else if what = 14 then
        sent(p, n)
    else if what = 15 then
        sized(p, n, number_read())
    else if what = 16 then
        (if n > 0 then sizes_shown(p, r, n) else ())
    else if what = 17 then
        screen_changed(p, n, number_read())
    else
        ()

fun steps{k:nat} .<k>. (p: !Plat, r: !Rend, offered: &Buf >> _, left: int(k)): void =
    if left = 0 then
        ()
    else let
        val what = number_read()
        val n = number_read()
    in
        if what = END then
            ()
        else let
            val () = step(p, r, offered, what, n)
            val () = println!("done running=", (if is_on(plat_running(p)) then 1 else 0): int)
            val () = fileref_flush(stdout_ref)
        in
            steps(p, r, offered, left - 1)
        end
    end

fn run(p: Plat, r: Rend): void = let
    val @(w, h) = platform_dimensions(p)
    val () = println!("window=open w=", w, " h=", h)
    val () = fileref_flush(stdout_ref)
    var offered: Buf = buf_make(64)
    val () = steps(p, r, offered, 1000000)
    val () = buf_free(offered)
in
    test_window_close(p, r)
end

implement main() = let
    val () = (
        case+ test_window_open() of
        | ~TestWindowOpen(p, r) => run(p, r)
        | ~TestWindowNone() => println!("window=none")
    ): void
    val live = mem_live()
    val () = println!("live=", live)
    val () = fileref_flush(stdout_ref)
in
    if live = 0 then 0 else 1
end
