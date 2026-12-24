#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "os_win/wide_room.sats"
staload "os_win/wide_room_c.sats"
#include "foundation/checked_ix.hats"

(* How many units a call wrote, the 0 with them; 0 for none. *)
fn units_put(room: &WideRoom, text: string):<!wrt> natLte(WIDE_ROOM_UNITS) = let
    val got =
        int_word(os_text_to_units(CP_UTF8, MB_ERR_INVALID_CHARS, text, ~1, room, WIDE_ROOM_UNITS))
in
    if got < 0 then
        0
    else if got <= WIDE_ROOM_UNITS then
        got
    else
        0
end

implement wide_text_put(room, text) = if units_put(room, text) > 0 then 0 else ~1

fn unit_of(c: natLt(128)):<> usint = g0int2uint_int_usint(c)

fun slashes_put{n:nat | n <= WIDE_ROOM_UNITS}{i:nat | i <= n} .<n-i>. (
    room: &WideRoom,
    n: int(n),
    i: int(i)
):<!wrt> void =
    if i < n then let
        val () = if room.[i] = unit_of(47) then room.[i] := unit_of(92)
    in
        slashes_put(room, n, i + 1)
    end

(* The bytes of word from the one numbered i on into the room, from the unit o on. *)
fun word_put{n,i,o:nat | i <= n; o + n - i <= WIDE_ROOM_UNITS} .<n-i>. (
    room: &WideRoom,
    o: int(o),
    word: string(n),
    i: size_t(i)
):<!wrt> void =
    if string_is_atend(word, i) then
        ()
    else let
        val c = char2int0(string_get_at(word, i))
        val () = room.[o] := g0int2uint_int_usint(c)
    in
        word_put(room, o + 1, word, succ(i))
    end

(* The whole path stands from this unit on: there is room in front of it for what makes it one without a limit. *)
#define FULL_START 8

macdef UNIT_BACKSLASH = 92

(* Where the path starts with its new front: X:\... has \\?\ before it, and the first '\' of \\server\share gives
   way to \\?\UNC. *)
fn front_put(room: &WideRoom):<!wrt> TextStart =
    if room.[FULL_START] <> unit_of(UNIT_BACKSLASH) then let
        val () = word_put(room, 4, "\\\\?\\", i2sz(0))
    in
        4
    end else if room.[FULL_START + 2] = unit_of(63) then
        FULL_START
    else if room.[FULL_START + 2] = unit_of(46) then
        FULL_START
    else let
        val () = word_put(room, 2, "\\\\?\\UNC", i2sz(0))
    in
        2
    end

implement wide_path_put(room, path) = let
    var given: WideRoom?
    val () = array_initize_elt<usint>(given, i2sz(WIDE_ROOM_UNITS), g0int2uint_int_usint(0))
    val units = units_put(given, path)
in
    if units <= 1 then
        ~1
    else let
        val () = slashes_put(given, units, 0)
        val full = ptr_add<usint>(addr@ room, FULL_START)
        val got = os_full_path{..}{FULL_START,WIDE_ROOM_UNITS - FULL_START}(
            view@ room | given,
            i2u(WIDE_ROOM_UNITS - FULL_START),
            full,
            the_null_ptr
        )
        val got = int_word(g0uint2int_uint_int(got))
    in
        if got <= 0 then
            ~1
        else if got >= WIDE_ROOM_UNITS - FULL_START then
            ~1
        else
            front_put(room)
    end
end
