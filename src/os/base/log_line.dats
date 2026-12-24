(* The log line of os/diag.sats: "[LEVEL] [file:line] [tag] message: detail" on the error stream, the
   level in colour on a terminal. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"

staload "airlock.sats"
staload "os/diag.sats"
staload "os/log_out.sats"

(* ---- The level ------------------------------------------------------------------------ *)

datatype LogLevel =
    | LogDebug
    | LogInfo
    | LogWarn
    | LogError

(* The level a line's word names, told by its first letter; a word of none counts as information. *)
fn level_of(word: string):<> LogLevel = let
    val word = airlock_string(word)
in
    if string_is_atend(word, i2sz(0)) then
        LogInfo()
    else let
        val first = string_get_at(word, i2sz(0))
    in
        if first = 'D' then
            LogDebug()
        else if first = 'W' then
            LogWarn()
        else if first = 'E' then
            LogError()
        else
            LogInfo()
    end
end

(* What a terminal is told before the level and after it. *)
typedef Paint = @{
    start = string,
    reset = string
}

fn paint_with(start: string):<> Paint = @{start = start, reset = "\033[0m"}

fn level_paint(level: LogLevel):<> Paint =
    case+ level of
    | LogError() => paint_with("\033[1;31m")
    | LogWarn() => paint_with("\033[1;33m")
    | LogInfo() => paint_with("\033[1;36m")
    | LogDebug() => paint_with("\033[1;30m")

fn paint_of(held: !LogHeld | level: LogLevel):<!wrt> Paint =
    if log_out_is_terminal(held | ) then
        level_paint(level)
    else
        @{start = "", reset = ""}

(* ---- The bytes of the line -------------------------------------------------------------- *)

(* A line is put together here and written at once, so another program's lines do not fall into it. One
   that is longer goes out a room at a time, whole, under the lock. *)
stadef ROOM_BYTES = 8192

macdef ROOM_BYTES = 8192

typedef Room = @[char][8192]
(* Where the next byte goes: there is always room for it. *)
typedef RoomEnd = natLt(8192)

(* The bytes from o to n of the room at l go out, in as many writes as the system makes of them. After
   a write that fails the rest is lost: there is nowhere left to tell it. *)
fun write_from{l:addr}{n,o:nat | o <= n; n <= ROOM_BYTES} .<n-o>. (
    held: !LogHeld, room: !array_v(char, l, ROOM_BYTES) | p: ptr(l),
    n: int(n),
    o: int(o)
):<!wrt> void =
    if o < n then let
        val start = ptr_add<char>(p, o)
        val got = log_out_write{l}{ROOM_BYTES,o,n - o}(held, room | start, n - o)
    in
        if got <= 0 then
            ()
        else
            write_from(held, room | p, n, o + got)
    end else
        ()

fn write_room{n:nat | n <= ROOM_BYTES}(held: !LogHeld | room: &Room, n: int(n)):<!wrt> void =
    write_from(held, view@ room | addr@ room, n, 0)

(* Each of those below puts its bytes from at on and answers where the next one goes; a room that is
   full is written, and the line goes on from its start. *)
fn put_char(held: !LogHeld | room: &Room, at: RoomEnd, c: char):<!wrt> RoomEnd = let
    val () = array_set_at_gint<char>(room, at, c)
in
    if at + 1 < ROOM_BYTES then
        at + 1
    else let
        val () = write_room(held | room, ROOM_BYTES)
    in
        0
    end
end

fun put_from{n,i:nat | i <= n} .<n-i>. (
    held: !LogHeld | room: &Room,
    at: RoomEnd,
    text: string(n),
    i: size_t(i)
):<!wrt> RoomEnd =
    if string_is_atend(text, i) then
        at
    else
        put_from(held | room, put_char(held | room, at, string_get_at(text, i)), text, succ(i))

fn put_text(held: !LogHeld | room: &Room, at: RoomEnd, text: string):<!wrt> RoomEnd =
    put_from(held | room, at, airlock_string(text), i2sz(0))

(* ---- The line number ---------------------------------------------------------------------- *)

(* The size of an int without its sign. *)
typedef Magnitude = [m:nat | m <= 2147483648] llint(m)

(* 10 to the power of k. *)
fn place_of(k: natLt(10)):<> [p:pos] llint(p) =
    case+ k of
    | 0 => 1LL
    | 1 => 10LL
    | 2 => 100LL
    | 3 => 1000LL
    | 4 => 10000LL
    | 5 => 100000LL
    | 6 => 1000000LL
    | 7 => 10000000LL
    | 8 => 100000000LL
    | _ => 1000000000LL

(* The place of the first digit of m, looked for from k down. *)
fun first_place{k:nat | k < 10} .<k>. (m: Magnitude, k: int(k)):<> natLt(10) =
    if k = 0 then
        0
    else if m >= place_of(k) then
        k
    else
        first_place(m, k - 1)

fn digit_at{m:nat | m <= 2147483648}(m: llint(m), k: natLt(10)):<> char = let
    val [p:int] place = place_of(k)
    prval () = quotient_le{m,p}()
in
    int2char0(48 + int_of_llint((m / place) % 10LL))
end

fun put_digits{k:nat | k < 10} .<k>. (
    held: !LogHeld | room: &Room,
    at: RoomEnd,
    m: Magnitude,
    k: int(k)
):<!wrt> RoomEnd = let
    val at = put_char(held | room, at, digit_at(m, k))
in
    if k = 0 then
        at
    else
        put_digits(held | room, at, m, k - 1)
end

fn put_number{v:int}(held: !LogHeld | room: &Room, at: RoomEnd, v: int(v)):<!wrt> RoomEnd = let
    val v = llint_of_any_int(v)
in
    if v < 0LL then let
        val m = 0LL - v
    in
        put_digits(held | room, put_text(held | room, at, "-"), m, first_place(m, 9))
    end else
        put_digits(held | room, at, v, first_place(v, 9))
end

(* ---- The line ------------------------------------------------------------------------------- *)

(* What a line tells: the word of its level, the place in the source, the part of the program, and the
   message with its detail ("" for none). *)
typedef Told = @{
    word = string,
    file = string,
    line = Int,
    tag = string,
    message = string,
    detail = string
}

fn put_level(
    held: !LogHeld | room: &Room,
    at: RoomEnd,
    word: string,
    paint: Paint
):<!wrt> RoomEnd = let
    val at = put_text(held | room, at, paint.start)
    val at = put_text(held | room, at, "[")
    val at = put_text(held | room, at, word)
    val at = put_text(held | room, at, "]")
in
    put_text(held | room, at, paint.reset)
end

fn put_place(held: !LogHeld | room: &Room, at: RoomEnd, told: Told):<!wrt> RoomEnd = let
    val at = put_text(held | room, at, " [")
    val at = put_text(held | room, at, told.file)
    val at = put_text(held | room, at, ":")
    val at = put_number(held | room, at, told.line)
in
    put_text(held | room, at, "]")
end

fn put_message(held: !LogHeld | room: &Room, at: RoomEnd, told: Told):<!wrt> RoomEnd = let
    val at = put_text(held | room, at, " [")
    val at = put_text(held | room, at, told.tag)
    val at = put_text(held | room, at, "] ")
    val at = put_text(held | room, at, told.message)
in
    if string_is_atend(airlock_string(told.detail), i2sz(0)) then
        at
    else
        put_text(held | room, put_text(held | room, at, ": "), told.detail)
end

fn line_write(held: !LogHeld | told: Told, paint: Paint):<!wrt> void = let
    var room: Room?
    val () = array_initize_elt<char>(room, i2sz(ROOM_BYTES), '\000')
    val at = put_level(held | room, 0, told.word, paint)
    val at = put_place(held | room, at, told)
    val at = put_message(held | room, at, told)
    val at = put_text(held | room, at, "\n")
in
    write_room(held | room, at)
end

(* One line at a time, whichever thread tells it. *)
fn line_tell(level: LogLevel, told: Told):<!wrt> void = let
    val (held | ()) = log_out_take()
    val () = line_write(held | told, paint_of(held | level))
in
    log_out_give(held | )
end

(* What is told for a developer alone is not written. *)
implement diag_log_raw(lvl, file, line, tag, msg, det) = let
    val level = level_of(lvl)
    val told = @{word = lvl, file = file, line = line, tag = tag, message = msg, detail = det}: Told
in
    case+ level of
    | LogDebug() => ()
    | LogInfo() => line_tell(level, told)
    | LogWarn() => line_tell(level, told)
    | LogError() => line_tell(level, told)
end
