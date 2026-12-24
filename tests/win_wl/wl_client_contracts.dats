(* The pure parts of the Wayland window, without a socket:
   - the numbers a word stands for, at the ends of their ranges;
   - every scale (60 to 960 in 120ths) with lengths up to 65536 and places on both sides of 0, against the
     definitions counted in 64 bits here;
   - the table of objects: a number is given once, is free again after delete_id alone, and a full table gives
     none;
   - the pauses before a frame without memory is tried again;
   - the client (win_wl/wl_client.sats) over streams of messages, right ones and wrong ones: a stream is read to
     its end or the connection is given up, and what the program is told and what goes out are the same whether
     the bytes come in one piece, seven at a time or one by one. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "win/event_words.sats"
staload "win/input.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_frames.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_scale.sats"
staload "win_wl/wl_wire.sats"

(* ---- Words ---- *)

fn int_of(v: uint): int = g0uint2int_uint_int(v)

fn uint_of(v: int): uint = g0int2uint_int_uint(v)

fn byte_of(v: uint): ByteValue = let
    val v = airlock_int(int_of(v land 255u))
in
    if v < 0 then 0 else if v > 255 then 255 else v
end

(* The bytes of the word stand at place 4 * i and after. *)
fn put_bytes{n:nat}{i:nat | 4 * i + 4 <= n}(b: !BufN(n), i: int(i), w: uint): void = let
    val () = bufn_set(b, 4 * i, byte_of(w))
    val () = bufn_set(b, 4 * i + 1, byte_of(w >> 8))
    val () = bufn_set(b, 4 * i + 2, byte_of(w >> 16))
in
    bufn_set(b, 4 * i + 3, byte_of(w >> 24))
end

fn word(v: uint): Word = let
    val b = bufn_make(4)
    val () = put_bytes(b, 0, v)
    val w = word_at(b, 0)
    val () = bufn_free(b)
in
    w
end

fn word_wrong(v: uint): Nat = let
    val w = word(v)
    val count = (if v > 2147483647u then 2147483647 else int_of(v)): int
in
    test_miss(word_count(w) = count)
        + test_miss(word_high(w) = int_of(v / 65536u))
        + test_miss(word_low(w) = int_of(v mod 65536u))
        + test_miss(word_has(w, 32768) = ((v / 32768u) mod 2u = 1u))
        + test_miss(word_has(w, 1) = (v mod 2u = 1u))
end

fn words_wrong(): Nat =
    word_wrong(0u)
        + word_wrong(1u)
        + word_wrong(65535u)
        + word_wrong(65536u)
        + word_wrong(2147483647u)
        + word_wrong(2147483648u)
        + word_wrong(2147483649u)
        + word_wrong(4294901760u)
        + word_wrong(4294967295u)
        + test_miss(word_held(word(4294967295u), 0, 5) = 0)
        + test_miss(word_held(word(4294967295u), ~5, 5) = ~1)
        + test_miss(word_held(word(2147483648u), ~5, 5) = ~5)
        + test_miss(word_held(word(2147483647u), ~5, 5) = 5)

(* ---- Scales ---- *)

fn wide(n: int): llint = g0int2int_int_llint(n)

(* The pixels of a length, a half up; at least one. *)
fn pixels_of(length: int, scale: int): llint = max(1LL, (wide(length) * wide(scale) + 60LL) / 120LL)

(* The greatest number of screen pixels at or before a place: rounded down on both sides of 0. *)
fn pixel_of(place: int, scale: int): llint = let
    val v = wide(place) * wide(scale)
in
    if v >= 0LL then
        v / 30720LL
    else
        ~((~v + 30719LL) / 30720LL)
end

fn place_ok(place: int, scale: Scale): bool = let
    val read = scaled_place(word(uint_of(place)), scale)
    val pixel = pixel_of(place, scale)
    val is_coordinate = pixel >= ~16777216LL andalso pixel <= 16777216LL
in
    if is_coordinate then
        wide(read) = pixel
    else
        wide(read) < ~16777216LL
end

(* n pixels of the screen at the scale: the nearest length is within half a logical pixel, and the least one that
   covers them does, where the one below it does not. *)
fn length_ok{n:pos | n <= 65536}(n: int(n), scale: Scale): bool = let
    val near = unscaled(n, scale)
    val up = unscaled_up(n, scale)
    val error = wide(near) * wide(scale) - wide(n) * 120LL
in
    wide(scaled(near, scale)) = pixels_of(near, scale)
        andalso (near = 1 orelse abs(error) * 2LL <= wide(scale))
        andalso wide(up) * wide(scale) >= wide(n) * 120LL
        andalso (up = 1 orelse wide(up - 1) * wide(scale) < wide(n) * 120LL)
end

fun lengths_wrong{n:pos | n <= 65536} .<n>. (n: int(n), scale: Scale, wrong: Nat): Nat = let
    val wrong = wrong + test_miss(length_ok(n, scale))
in
    if n > 97 then
        lengths_wrong(n - 97, scale, wrong)
    else
        wrong
end

fun places_wrong{k:nat} .<k>. (k: int(k), place: int, scale: Scale, wrong: Nat): Nat =
    if k > 0 then
        places_wrong(k - 1, place + 7919, scale, wrong + test_miss(place_ok(place, scale)))
    else
        wrong

fun scales_wrong{s:int | 60 <= s; s <= 961} .<961-s>. (scale: int(s), wrong: Nat): Nat =
    if scale <= 960 then let
        val lengths = lengths_wrong(65536, scale, 0)
        val places = places_wrong(200, ~800000, scale, 0)
        val ends =
            test_miss(place_ok(2147483647, scale)) + test_miss(place_ok(~2147483647 - 1, scale))
    in
        scales_wrong(scale + 1, wrong + lengths + places + ends)
    end else
        wrong

fn chosen_wrong(): Nat =
    test_miss(scale_of(0, 0, 0) = 120)
        + test_miss(scale_of(0, 0, 2) = 240)
        + test_miss(scale_of(0, 3, 2) = 360)
        + test_miss(scale_of(150, 3, 2) = 150)
        + test_miss(scale_of(1, 3, 2) = 60)
        + test_miss(scale_of(65535, 0, 0) = 960)
        + test_miss(scale_of(0, 65535, 0) = 960)
        + test_miss(scale_of(0, 0, 8) = 960)

(* ---- Objects ---- *)

(* New ones until there is no room, k at most: how many there were, each with a number of its own above the
   last. *)
fun filled{k:nat} .<k>. (table: !ObjectTable, k: int(k), last: int, n: Nat): Nat =
    if k = 0 then
        0
    else let
        val object = object_new(table, IF_wl_buffer())
    in
        if object_is(object) then let
            val number = word_count(object_word(object))
        in
            if number > last then
                filled(table, k - 1, number, n + 1)
            else
                0
        end else
            n
    end

fn objects_wrong(): Nat = let
    val table = objects_make()
    val first = object_new(table, IF_wl_callback())
    val number = object_word(first)
    val n = filled(table, ALL_OBJECTS, word_count(number), 0)
    val full = test_miss(~object_room(table, 1)) + test_miss(n > 0)
    (* a number that is gone is not free before the compositor has said so *)
    val () = object_gone(table, first)
    val none = object_new(table, IF_wl_callback())
    val early = test_miss(~object_is(none))
    val () = object_forgotten(table, number)
    val again = object_new(table, IF_wl_surface())
    val given = test_miss(word_same(object_word(again), number)) + test_miss(~object_room(table, 1))
    (* delete_id of one that is there, of the display, and of numbers beyond the table, frees nothing *)
    val () = object_forgotten(table, number)
    val () = object_forgotten(table, word(1u))
    val () = object_forgotten(table, word(0u))
    val () = object_forgotten(table, word(4294967295u))
    val () = object_forgotten(table, word(64u))
    val kept = test_miss(~object_room(table, 1))
    (* the compositor's own: one the table has room for, and one it has not *)
    val theirs = object_given(table, IF_wl_data_offer(), word(4278190080u))
    val beyond = object_given(table, IF_wl_data_offer(), word(4278194176u))
    val known = object_known(table, IF_wl_data_offer(), word(4278190080u))
    val unknown = object_known(table, IF_wl_data_offer(), word(4278190081u))
    val offers =
        test_miss(object_is(theirs))
            + test_miss(~object_is(beyond))
            + test_miss(object_is(known))
            + test_miss(~object_is(unknown))
    val () = objects_free(table)
in
    full + early + given + kept + offers
end

(* ---- Streams ---- *)

#define STREAM_BYTES 16384
#define STREAM_WORDS 4096

vtypedef Stream = BufN(STREAM_BYTES)

fn dice(seed: &uint >> _, n: uint): uint = let
    val () = seed := seed * 1103515245u + 12345u
in
    (seed / 65536u) mod n
end

(* The same as a number below n. *)
fn dice_below{n:pos}(seed: &uint >> _, n: int(n)): natLt(n) = let
    val v = airlock_int(int_of(dice(seed, uint_of(n))))
in
    if v < 0 then 0 else if v < n then v else 0
end

fn put(stream: !Stream, i: int, w: uint): void = let
    val i = airlock_int(i)
in
    if i < 0 then
        ()
    else if i < STREAM_WORDS then
        put_bytes(stream, i, w)
    else
        ()
end

fn char_at{n,k:nat}(s: string(n), k: int(k), n: int(n)): uint =
    if k < n then
        char2u2uint0(string_get_at_gint(s, k))
    else
        0u

(* The characters of the text from number k on, four to a word, and its NUL. *)
fun put_chars{n,k:nat | k <= n + 4} .<n+4-k>. (
    stream: !Stream,
    at: int,
    s: string(n),
    k: int(k),
    n: int(n)
): void =
    if k <= n then let
        val low = char_at(s, k, n) lor (char_at(s, k + 1, n) << 8)
        val high = char_at(s, k + 2, n) lor (char_at(s, k + 3, n) << 8)
        val () = put(stream, at, low lor (high << 16))
    in
        put_chars(stream, at + 1, s, k + 4, n)
    end else
        ()

(* wl_registry.global, from the registry with the number 2. *)
fn put_global(stream: !Stream, at: int, name: uint, interface: string, version: uint): int = let
    val interface = airlock_string(interface)
    val n = sz2i(string1_length(interface))
    val words = 5 + (n + 4) / 4
    val () = put(stream, at, 2u)
    val () = put(stream, at + 1, uint_of(4 * words) << 16)
    val () = put(stream, at + 2, name)
    val () = put(stream, at + 3, uint_of(n + 1))
    val () = put_chars(stream, at + 4, interface, 0, n)
    val () = put(stream, at + words - 1, version)
in
    at + words
end

(* What a compositor says first: all it has, and the answer to the first sync. *)
fn put_beginning(stream: !Stream): int = let
    val at = put_global(stream, 0, 1u, "wl_compositor", 6u)
    val at = put_global(stream, at, 2u, "wl_shm", 1u)
    val at = put_global(stream, at, 3u, "xdg_wm_base", 6u)
    val at = put_global(stream, at, 4u, "wl_seat", 9u)
    val at = put_global(stream, at, 5u, "wl_output", 4u)
    val at = put_global(stream, at, 6u, "wl_data_device_manager", 3u)
    val at = put_global(stream, at, 7u, "zwp_primary_selection_device_manager_v1", 1u)
    val at = put_global(stream, at, 8u, "zxdg_decoration_manager_v1", 1u)
    val at = put_global(stream, at, 9u, "wp_viewporter", 1u)
    val at = put_global(stream, at, 10u, "wp_fractional_scale_manager_v1", 1u)
    val at = put_global(stream, at, 11u, "wp_cursor_shape_manager_v1", 1u)
    val at = put_global(stream, at, 12u, "zwp_linux_dmabuf_v1", 5u)
in
    at
end

fn some_word(seed: &uint >> _): uint = let
    val kind = dice(seed, 10u)
in
    if kind < 4u then
        dice(seed, 8u)
    else if kind < 6u then
        dice(seed, 48u)
    else if kind = 6u then
        256u * dice(seed, 2000u)
    else if kind = 7u then
        4278190080u + dice(seed, 4u)
    else if kind = 8u then
        4294967295u - dice(seed, 3u)
    else
        dice(seed, 65536u) * 65536u + dice(seed, 65536u)
end

fun put_words{k:nat} .<k>. (stream: !Stream, at: int, k: int(k), seed: &uint >> _): void =
    if k > 0 then let
        val () = put(stream, at, some_word(seed))
    in
        put_words(stream, at + 1, k - 1, seed)
    end else
        ()

typedef StreamEnd = natLte(STREAM_WORDS)

(* Messages up to the end of the stream: to any object, of any number and length. Most of them are too short for
   what they say they are, and one in 200 has a size no message has. *)
fun put_broken{a:nat | a <= STREAM_WORDS} .<STREAM_WORDS-a>. (
    stream: !Stream,
    at: int(a),
    seed: &uint >> _
): StreamEnd = let
    val more = dice_below(seed, 9)
    val words = more + 2
in
    if at + words > STREAM_WORDS then
        at
    else let
        val object = (
            if dice(seed, 6u) = 0u then
                4278190080u + dice(seed, 5u)
            else
                1u + dice(seed, 40u)
        ): uint
        (* the display's error ends a stream: it is not told often *)
        val object = (
            if object = 1u andalso dice(seed, 50u) > 0u then
                2u
            else
                object
        ): uint
        val () = put(stream, at, object)
        val size = (
            if dice(seed, 200u) = 0u then
                dice(seed, 65536u)
            else
                uint_of(4 * words)
        ): uint
        val () = put(stream, at + 1, (size << 16) lor dice(seed, 10u))
        val () = put_words(stream, at + 2, more, seed)
    in
        put_broken(stream, at + words, seed)
    end
end

(* The objects that are there once the window is, by their numbers. *)
typedef Targets = @{
    pointer = uint,
    keyboard = uint,
    surface = uint,
    xdg_surface = uint,
    toplevel = uint,
    fractional = uint,
    seat = uint,
    wm_base = uint,
    data_device = uint,
    primary_device = uint
}

(* The object a message is for, and whether its arguments may be any words at all: elsewhere one of them can be
   the length of a text, which is to end within the message. *)
fn some_target(targets: &Targets, seed: &uint >> _): @(uint, bool) = let
    val k = dice(seed, 24u)
in
    if k < 6u then
        @(targets.pointer, true)
    else if k < 11u then
        @(targets.keyboard, true)
    else if k = 11u then
        @(targets.surface, true)
    else if k < 14u then
        @(targets.xdg_surface, true)
    else if k < 16u then
        @(targets.toplevel, true)
    else if k = 16u then
        @(targets.fractional, true)
    else if k = 17u then
        @(targets.wm_base, true)
    else if k = 18u then
        @(targets.data_device, false)
    else if k = 19u then
        @(targets.primary_device, false)
    else if k < 22u then
        @(4278190080u + dice(seed, 5u), false)
    else if dice(seed, 20u) = 0u then
        @(targets.seat, true)
    else
        @(3u + dice(seed, 40u), false)
end

#define RIGHT_WORDS 16
#define RIGHT_ARGUMENTS 14

fun put_small{k:nat} .<k>. (stream: !Stream, at: int, k: int(k), seed: &uint >> _): void =
    if k > 0 then let
        val () = put(stream, at, dice(seed, 41u))
    in
        put_small(stream, at + 1, k - 1, seed)
    end else
        ()

(* Messages a compositor could send: every one has the words of the longest, and more. *)
fun put_right{a:nat | a <= STREAM_WORDS} .<STREAM_WORDS-a>. (
    stream: !Stream,
    at: int(a),
    targets: &Targets,
    seed: &uint >> _
): StreamEnd =
    if at + RIGHT_WORDS > STREAM_WORDS then
        at
    else let
        val @(object, any) = some_target(targets, seed)
        val () = put(stream, at, object)
        val () = put(stream, at + 1, (64u << 16) lor dice(seed, 10u))
        val () =
            if any then
                put_words(stream, at + 2, RIGHT_ARGUMENTS, seed)
            else
                put_small(stream, at + 2, RIGHT_ARGUMENTS, seed)
    in
        put_right(stream, at + RIGHT_WORDS, targets, seed)
    end

(* ---- Frames there is no memory for ---- *)

fn is_long(news: RetryNews): bool =
    case+ news of
    | RetryNothing() => false
    | RetryLong() => true

(* A frame is refused at now, while the compositor has nothing to give back: nothing is told before the pause is
   over, and one KindExpose then. Only where the longest pause begins for the first time that is said. *)
fn pause_wrong{n:nat | n <= 1000000000}(
    r: &Client >> _,
    now: llint(n),
    pause: llint,
    long: bool
): Nat = let
    val text = bufn_make(KEY_TEXT_BYTES)
    val () = row_later(r)
    val begun = test_miss(is_long(client_retry(r, now)) = long)
    val due = retry_due(r)
    val length = test_miss(due = now + pause * 1000000LL)
    (* a wait that ends before, for something else *)
    val before = test_miss(~is_long(client_retry(r, now))) + test_miss(events_waiting(r) = 0)
    val () = row_later(r)
    val same = test_miss(retry_due(r) = due)
    val after = test_miss(~is_long(client_retry(r, 1000000000000LL)))
    val told = test_miss(events_waiting(r) = 1) + test_miss(retry_due(r) = 0LL)
    (* the one KindExpose *)
    val _ = event_take(r, text)
    val left = test_miss(events_waiting(r) = 0)
    val () = bufn_free(text)
in
    begun + length + before + same + after + told + left
end

fn retries_wrong(): Nat = let
    var r: Client = client_make()
    val idle = test_miss(retry_due(r) = 0LL) + test_miss(~is_long(client_retry(r, 5LL)))
    val still = test_miss(retry_due(r) = 0LL) + test_miss(events_waiting(r) = 0)
    val short =
        pause_wrong(r, 0LL, 250LL, false)
            + pause_wrong(r, 7LL, 500LL, false)
            + pause_wrong(r, 1000000000LL, 1000LL, false)
            + pause_wrong(r, 3LL, 2000LL, false)
    val long =
        pause_wrong(r, 0LL, 4000LL, true)
            + pause_wrong(r, 0LL, 4000LL, false)
            + pause_wrong(r, 0LL, 4000LL, false)
    val () = row_later(r)
    val () = client_lose(r, LostClosed())
    val lost = test_miss(retry_due(r) = 0LL)
    val () = client_free(r)
in
    idle + still + short + long + lost
end

(* ---- What a client makes of a stream ---- *)

fn mixed(digest: uint, v: int): uint = (digest * 31u) lxor uint_of(v)

fun bytes_mixed{n,i,e:nat | i <= e; e <= n} .<e-i>. (
    b: !BufN(n),
    i: int(i),
    e: int(e),
    digest: uint
): uint =
    if i < e then
        bytes_mixed(b, i + 1, e, mixed(digest, bufn_get(b, i)))
    else
        digest

fn button_number(button: ButtonRead): int =
    case+ button of
    | ReadNoButton() => 0
    | ReadLeft() => 1
    | ReadMiddle() => 2
    | ReadRight() => 3
    | ReadWheelUp() => 4
    | ReadWheelDown() => 5

(* The events that wait, k at most; more of them are told as a sum of 0. *)
fun events_taken{k:nat} .<k>. (
    r: &Client >> _,
    text: !BufN(KEY_TEXT_BYTES),
    k: int(k),
    digest: uint,
    count: &int >> _
): uint =
    if k = 0 then
        0u
    else if events_waiting(r) > 0 then let
        val event = event_take(r, text)
        val () = count := count + 1
        val digest = mixed(digest, event.raw.x)
        val digest = mixed(digest, event.raw.y)
        val digest = mixed(digest, button_number(event.raw.button))
        val digest = mixed(digest, event.raw.key)
        val digest = mixed(digest, event.raw.letter)
        val digest = bytes_mixed(text, 0, event.typed, mixed(digest, event.typed))
    in
        events_taken(r, text, k - 1, digest, count)
    end else
        digest

(* What a client told and sent so far, and how many events it told. *)
typedef Sums = @{
    digest = uint,
    events = int
}

(* Everything goes out and every event is taken. *)
fn drained(r: &Client >> _, text: !BufN(KEY_TEXT_BYTES), sums: &Sums >> _): void = let
    val @(from, to) = output_waiting(r)
    val sent = bytes_mixed(r.output, from, to, sums.digest)
    val () = output_sent(r, to - from)
    val () = sums.digest := events_taken(r, text, 100000, sent, sums.events)
in
    client_settle(r)
end

#define NOW 1000000LL

(* Steps until no whole message is left; false when one stays that never goes. *)
fun stepped{k:nat} .<k>. (
    r: &Client >> _,
    text: !BufN(KEY_TEXT_BYTES),
    sums: &Sums >> _,
    k: int(k),
    blocked: bool
): bool =
    if k = 0 then
        false
    else let
        val step = client_step(r, NOW)
    in
        case+ step of
        | StepIdle() => true
        | StepLost() => true
        | StepBlocked() =>
            if blocked then
                false
            else let
                val () = drained(r, text, sums)
            in
                stepped(r, text, sums, k - 1, true)
            end
        | StepSend() => let
                val () = selection_send_asked(r)
            in
                stepped(r, text, sums, k - 1, false)
            end
        | StepKeymap() => stepped(r, text, sums, k - 1, false)
        | StepFormats() => stepped(r, text, sums, k - 1, false)
        | StepUnused() => stepped(r, text, sums, k - 1, false)
        | StepUndecorated() => stepped(r, text, sums, k - 1, false)
        | StepDone() => stepped(r, text, sums, k - 1, false)
    end

fun copied{e:nat | e <= INPUT_BYTES} .<INPUT_BYTES-e>. (
    input: !InputBytes,
    e: int(e),
    stream: !Stream,
    i: Nat,
    to: int
): void =
    if e >= INPUT_BYTES then
        ()
    else if i >= to then
        ()
    else if i < STREAM_BYTES then let
        val () = bufn_set(input, e, bufn_get(stream, i))
    in
        copied(input, e + 1, stream, i + 1, to)
    end else
        ()

(* The bytes from number i on, so many at a time. *)
fun fed{i,to:nat | i <= to; to <= STREAM_BYTES}{p:pos} .<to-i>. (
    r: &Client >> _,
    text: !BufN(KEY_TEXT_BYTES),
    stream: !Stream,
    i: int(i),
    to: int(to),
    piece: int(p),
    sums: &Sums >> _
): bool =
    if i >= to then
        true
    else if client_is_lost(r) then
        true
    else let
        val n = (if piece < to - i then piece else to - i): [n:pos | i + n <= to] int(n)
        val e = input_end(r)
        val () = copied(r.input, e, stream, i, i + n)
        val () = input_came(r, n)
    in
        if stepped(r, text, sums, 20000, false) then
            fed(r, text, stream, i + n, to, piece, sums)
        else
            false
    end

(* The first words of the stream. *)
fn begun(
    r: &Client >> _,
    text: !BufN(KEY_TEXT_BYTES),
    stream: !Stream,
    words: int,
    sums: &Sums >> _
): bool = let
    val words = airlock_int(words)
in
    if words < 0 then
        false
    else if words <= STREAM_WORDS then
        fed(r, text, stream, 0, 4 * words, STREAM_BYTES, sums)
    else
        false
end

(* Everything the compositor has is there, and the window. *)
fn opened(r: &Client >> _, text: !BufN(KEY_TEXT_BYTES), sums: &Sums >> _): bool = let
    val stream = bufn_make(STREAM_BYTES)
    val () = client_begin(r)
    val words = put_beginning(stream)
    val began = begun(r, text, stream, words, sums)
    val () = window_begin(r)
    (* wl_seat.capabilities: a pointer and a keyboard *)
    val () = put(stream, 0, uint_of(word_count(object_word(r.ids.seat))))
    val () = put(stream, 1, 12u << 16)
    val () = put(stream, 2, 3u)
    val seated = fed(r, text, stream, 0, 12, 12, sums)
    val () = bufn_free(stream)
in
    began andalso seated
end

fn number_of{k:int}(object: ObjectOr0(k)): uint = uint_of(word_count(object_word(object)))

fn targets_of(): Targets = let
    var r: Client = client_make()
    val text = bufn_make(KEY_TEXT_BYTES)
    var sums: Sums = @{digest = 0u, events = 0}
    val opened = opened(r, text, sums)
    val () = if ~opened then println!("the window does not open")
    val targets = @{
        pointer = number_of(r.ids.pointer),
        keyboard = number_of(r.ids.keyboard),
        surface = number_of(r.ids.surface),
        xdg_surface = number_of(r.ids.xdg_surface),
        toplevel = number_of(r.ids.toplevel),
        fractional = number_of(r.ids.fractional),
        seat = number_of(r.ids.seat),
        wm_base = number_of(r.ids.wm_base),
        data_device = number_of(r.ids.data_device),
        primary_device = number_of(r.ids.primary_device)
    }
    val () = bufn_free(text)
    val () = client_free(r)
in
    targets
end

fn targets_wrong(t: Targets): Nat =
    test_miss(t.pointer > 0u andalso t.keyboard > 0u andalso t.surface > 0u)
        + test_miss(t.xdg_surface > 0u andalso t.toplevel > 0u andalso t.fractional > 0u)
        + test_miss(t.seat > 0u andalso t.wm_base > 0u)
        + test_miss(t.data_device > 0u andalso t.primary_device > 0u)

typedef Told = @{
    (* the stream was read to its end, or to the end of the connection *)
    ended = bool,
    lost = bool,
    digest = uint,
    events = int
}

fn stream_told(stream: !Stream, words: StreamEnd, piece: intGt(0)): Told = let
    var r: Client = client_make()
    val text = bufn_make(KEY_TEXT_BYTES)
    var sums: Sums = @{digest = 7u, events = 0}
    val began = opened(r, text, sums)
    val ended = fed(r, text, stream, 0, 4 * words, piece, sums)
    val () = drained(r, text, sums)
    val told = @{
        ended = began andalso ended,
        lost = client_is_lost(r),
        digest = sums.digest,
        events = sums.events
    }
    val () = bufn_free(text)
    val () = client_free(r)
in
    told
end

fn same(a: Told, b: Told): bool =
    a.ended
        andalso b.ended
        andalso a.lost = b.lost
        andalso a.digest = b.digest
        andalso a.events = b.events

(* What the rounds of one kind came to. *)
typedef Rounds = @{
    lost = int,
    events = int
}

fun streams_wrong{k:nat} .<k>. (
    stream: !Stream,
    k: int(k),
    right: bool,
    targets: &Targets,
    seed: &uint >> _,
    rounds: &Rounds >> _,
    errors: Nat
): Nat =
    if k = 0 then
        errors
    else let
        val words = (
            if right then
                put_right(stream, 0, targets, seed)
            else
                put_broken(stream, 0, seed)
        ): StreamEnd
        val whole = stream_told(stream, words, STREAM_BYTES)
        val sevens = stream_told(stream, words, 7)
        val ones = stream_told(stream, words, 1)
        val () = if whole.lost then rounds.lost := rounds.lost + 1
        val () = rounds.events := rounds.events + whole.events
        val miss = test_miss(same(whole, sevens)) + test_miss(same(whole, ones))
        val () = if miss > 0 then println!("stream=", k, " is told otherwise in pieces")
    in
        streams_wrong(stream, k - 1, right, targets, seed, rounds, errors + miss)
    end

#define ROUNDS 300

implement main() = let
    val live = mem_live()
    val words = words_wrong()
    val () = println!("event=wayland_words errors=", words)
    val scales = scales_wrong(60, 0) + chosen_wrong()
    val () = println!("event=wayland_scales scales=", 901, " errors=", scales)
    val objects = objects_wrong()
    val () = println!("event=wayland_objects errors=", objects)
    val retries = retries_wrong()
    val () = println!("event=wayland_retries errors=", retries)
    var targets: Targets = targets_of()
    val there = targets_wrong(targets)
    val stream = bufn_make(STREAM_BYTES)
    var seed: uint = 20261224u
    var rounds: Rounds = @{lost = 0, events = 0}
    val right = streams_wrong(stream, ROUNDS, true, targets, seed, rounds, 0)
    (* the streams that were to be read are: few are given up, and the program hears of much *)
    val read = test_miss(rounds.lost < 30) + test_miss(rounds.events > 5000)
    val () = println!(
        "event=wayland_streams kind=right rounds=",
        ROUNDS,
        " lost=",
        rounds.lost,
        " events=",
        rounds.events,
        " errors=",
        there + right + read
    )
    val () = rounds := @{lost = 0, events = 0}
    val broken = streams_wrong(stream, ROUNDS, false, targets, seed, rounds, 0)
    val () = println!(
        "event=wayland_streams kind=broken rounds=",
        ROUNDS,
        " lost=",
        rounds.lost,
        " errors=",
        broken
    )
    val () = bufn_free(stream)
    val left = test_miss(mem_live() = live)
    val () = println!("event=wayland_memory errors=", left)
in
    if words + scales + objects + retries + there + right + read + broken + left = 0 then
        0
    else
        1
end
