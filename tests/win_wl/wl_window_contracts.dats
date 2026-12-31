(* The runner of the tests of the Wayland window (tests/win_wl/verify_wayland_window.py and
   tests/win_wl/verify_weston.py): opens the window and does what the numbers on its standard input ask, two for
   each step (what, and with what), and tells what came of it in one line. The steps up to 12 are those of the
   X11 window's runner (tests/win/x11_window_contracts.dats).

   1 ms    waits for news
   2 _     takes the next event
   3 _     takes the events that are there, and tells how many
   4 s     offers selection s (0 the clipboard, 1 the last selected text)
   5 s     asks for selection s
   6 n     from now on the contents offered are n bytes of text
   7 n     the same of an image: the signature of a PNG and n bytes
   8 _     opens the input method
   9 fd    the wait also ends when fd has news
   10 _    from now on a termination signal is waited for
   11 _    tells whether one came, and whether each selection is this window's
   12 _    ends
   13 c    shows a frame of the colour c, of the size of the window as the last resize told it
   14 _    tells how many events are there
   15 f    asks which buffers of the graphics card there can be, of the format f
   16 _    stops, as the program does when its window was closed
   17 f    shows a buffer of the graphics card, of the format f, after step 15 *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "flag.sats"
staload "mem.sats"
staload "airlock.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win_wl/wl_test_surface.sats"
staload "os/stop_signal.sats"

#define PASTE_ROOM 4194305

(* ---- Contents and what they are told by ---- *)

fun push_text{n:nat} .<n>. (b: &Buf >> _, n: int(n)): void =
    if n > 0 then let
        val () = buf_push(b, 32 + arith_nmod(n, 95))
    in
        push_text(b, n - 1)
    end else
        ()

fun sum_from{c,n,i:nat | i <= n; n <= c} .<n-i>. (
    b: !BufN(c),
    n: int(n),
    i: int(i),
    sum: natLt(65521)
): natLt(65521) =
    if i < n then
        sum_from(b, n, i + 1, arith_nmod(sum * 31 + bufn_get(b, i), 65521))
    else
        sum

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
    | KindSelReq() => "asked"
    | KindSelNotify() => "told"
    | KindSelClear() => "lost"
    | KindSystem() => "system"

fn button_number(button: ButtonRead): int =
    case+ button of
    | ReadNoButton() => 0
    | ReadLeft() => 1
    | ReadMiddle() => 2
    | ReadRight() => 3
    | ReadWheelUp() => 4
    | ReadWheelDown() => 5

fn held_number(held: bool, number: int): int = if held then number else 0

fn mods_number(mods: Mods): int =
    held_number(mods.shift, 1) + held_number(mods.ctrl, 4) + held_number(mods.alt, 8)

fun print_bytes{c,n,i:nat | i <= n; n <= c} .<n-i>. (b: !BufN(c), n: int(n), i: int(i)): void =
    if i < n then let
        val () = print!(" ", bufn_get(b, i))
    in
        print_bytes(b, n, i + 1)
    end else
        ()

fn tell_text(p: !Plat): void = let
    val @(text, n) = plat_key_text(p)
    val () = print!(" typed=", n)
    val () = if n >= 0 then print_bytes(text, n, 0) else ()
in
    bufn_free(text)
end

fn tell_paste(p: !Plat): void = let
    val b = bufn_make(PASTE_ROOM)
    val n = plat_read(p, b, PASTE_ROOM)
    val () = print!(" bytes=", n, " sum=", sum_from(b, n, 0, 0))
in
    bufn_free(b)
end

(* What the program does with a size: a number that is none is not taken. *)
fn resized(p: !Plat, w: PxRead, h: PxRead): void =
    if w <= 0 then
        ()
    else if h > 0 then
        plat_set_wh(p, w, h)
    else
        ()

fn tell_event(p: !Plat, data: !Buf): void = let
    val ev = plat_next(p)
    val () = print!(
        "event=",
        kind_name(ev.kind),
        " x=",
        ev.x,
        " y=",
        ev.y,
        " button=",
        button_number(ev.button),
        " mods=",
        mods_number(ev.mods),
        " key=",
        ev.key,
        " letter=",
        ev.letter
    )
    val () = (
        case+ ev.kind of
        | KindKey() => tell_text(p)
        | KindSelReq() => plat_reply(p, plat_request(p), data)
        | KindSelNotify() => tell_paste(p)
        | KindNone() => ()
        | KindClose() => ()
        | KindResize() => resized(p, ev.x, ev.y)
        | KindExpose() => ()
        | KindDown() => ()
        | KindUp() => ()
        | KindMotion() => ()
        | KindWheel() => ()
        | KindSelClear() => ()
        | KindSystem() => ()
    ): void
in
    print_newline()
end

fun take_all{k:nat} .<k>. (p: !Plat, left: int(k), taken: Nat): Nat =
    if left = 0 then
        taken
    else if plat_pending(p) = 0 then
        taken
    else let
        (* no matter which *)
        val _ = plat_next(p)
    in
        take_all(p, left - 1, taken + 1)
    end

(* ---- Steps ---- *)

fn selection_of(s: int): Selection = if s = 0 then SelClipboard() else SelPrimary()

fn contents_be(data: &Buf >> _, start: string, n: Int): void = let
    val () = buf_free(data)
    val () = data := buf_make(64)
    val () = buf_push_cstr(data, start)
    val () = if n >= 0 then push_text(data, n) else ()
in
    println!("contents=", buf_len(data))
end

fn wait_told(p: !Plat, ms: Int): void =
    if ms >= ~1 then let
        (* a line of the log can come out of the wait: it is not to stand in the middle of this one *)
        val ready = plat_wait(p, ms)
    in
        println!("ready=", ready)
    end else
        println!("ready=refused")

fn wake_told(p: !Plat, fd: Int): void =
    if fd >= ~1 then let
        val () = plat_also_wake(p, fd)
    in
        println!("wake=", fd)
    end else
        println!("wake=refused")

#define END 12

(* False after the last step. *)
fn step(p: !Plat, data: &Buf >> _, what: Int, n: Int): bool = let
    val () =
        if what = 1 then
            wait_told(p, n)
        else if what = 2 then
            tell_event(p, data)
        else if what = 3 then
            println!("taken=", take_all(p, 1000, 0))
        else if what = 4 then let
            val () = plat_own(p, selection_of(n))
        in
            println!("own=", n)
        end else if what = 5 then let
            val () = plat_paste(p, selection_of(n))
        in
            println!("paste=", n)
        end else if what = 6 then
            contents_be(data, "", n)
        else if what = 7 then
            contents_be(data, "\211PNG\r\n\032\n", n)
        else if what = 8 then let
            val () = plat_ensure_im(p)
        in
            println!("input=asked")
        end else if what = 9 then
            wake_told(p, n)
        else if what = 10 then let
            val () = stop_signal_watch()
        in
            println!("signals=watched")
        end else if what = 11 then
            println!(
                "stopped=",
                stop_signal_came(),
                " running=",
                is_on(plat_running(p)),
                " clipboard=",
                plat_owns(p, SelClipboard()),
                " primary=",
                plat_owns(p, SelPrimary())
            )
        else if what = 13 then
            test_frame(p, g0int2uint_int_uint(n))
        else if what = 14 then let
            val pending = plat_pending(p)
        in
            println!("pending=", pending)
        end else if what = 15 then
            test_card(p, g0int2uint_int_uint(n))
        else if what = 16 then let
            val () = plat_stop(p)
        in
            println!("stop=asked")
        end else if what = 17 then
            test_card_frame(p, g0int2uint_int_uint(n))
        else
            println!("end=asked")
    val () = fileref_flush(stdout_ref)
in
    what >= 1 andalso what <> END andalso what <= 17
end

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

fun steps{k:nat} .<k>. (p: !Plat, data: &Buf >> _, left: int(k)): void =
    if left = 0 then
        ()
    else let
        val what = number_read()
        val n = number_read()
    in
        if step(p, data, what, n) then
            steps(p, data, left - 1)
        else
            ()
    end

fn run(p: Plat): int = let
    val @(w, h) = platform_dimensions(p)
    val () = println!("window=open w=", w, " h=", h)
    val () = fileref_flush(stdout_ref)
    var data: Buf = buf_make(1)
    val () = steps(p, data, 100000)
    val () = buf_free(data)
    val () = plat_close(p)
    val live = mem_live()
    val () = println!("live=", live)
in
    if live = 0 then 0 else 1
end

implement main() =
    case+ plat_open() of
    | ~PlatReady(p) => run(p)
    | ~PlatRefused(_) => let
            val () = println!("window=none")
        in
            0
        end
