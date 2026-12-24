(* The connection of a Wayland window (win_wl/wl_link.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "foundation/doc_pixel.sats"
staload "foundation/instant.sats"
staload "mem.sats"
staload "os/process.sats"
staload "os/stop_signal.sats"
staload "os/wake.sats"
staload "os_posix/descriptor.sats"
staload "os_posix/wait.sats"
staload "win/keymap.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_cursor.sats"
staload "win_wl/wl_descriptor.sats"
staload "win_wl/wl_link.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_scale.sats"
staload "win_wl/wl_shared_memory.sats"
staload "win_wl/wl_transfer.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/quotient.hats"

implement instant_now() = let
    val now = mono_ns()
in
    if now <= 4611686018427387904LL then
        now
    else
        4611686018427387904LL
end

(* ---- Pipes that were asked into ---- *)

fun asked_freed{n:nat} .<n>. (asked: AskedRow(n)):<!wrt> void =
    case+ asked of
    | ~AskedNone() => ()
    | ~AskedMore(pf | fd, _, rest) => let
            val () = descriptor_close(pf | fd)
        in
            asked_freed(rest)
        end

fun asked_exceeds{n,k:nat} .<n>. (asked: !AskedRow(n), k: int(k)):<> bool =
    case+ asked of
    | AskedNone() => false
    | AskedMore(_ | _, _, rest) => if k = 0 then true else asked_exceeds(rest, k - 1)

fun asked_extended{n,d:nat} .<n>. (
    pf: FdHeld(d) | asked: &AskedRow(n) >> AskedRow(n + 1),
    fd: int(d),
    form: SelectionForm
):<!wrt> void =
    case+ asked of
    | ~AskedNone() => asked := AskedMore(pf | fd, form, AskedNone())
    | @AskedMore(_ | _, _, rest) => let
            val () = asked_extended(pf | rest, fd, form)
        in
            fold@(asked)
        end

implement link_pipe_asked(r) =
    case+ r.asked of
    | AskedNone() => PipeNotAsked()
    | ~AskedMore(pf | fd, form, rest) => let
            val () = r.asked := rest
        in
            PipeAsked(pf | fd, form)
        end

(* ---- The descriptors that come with messages ---- *)

(* The map is a C string: its NUL is no part of the text. *)
fn text_length{n:pos}(text: !BufN(n), n: int(n)):<> [k:nat | k <= n] int(k) =
    if bufn_get(text, n - 1) = 0 then n - 1 else n

fn keymap_refused(reason: string):<1> Keymap = let
    val () = println!("event=keyboard_map status=rejected reason=", reason, " fallback=us")
in
    keymap_us()
end

fn keymap_in{n:pos}(text: !BufN(n), n: int(n)):<1> Keymap =
    case+ keymap_read(text, text_length(text, n)) of
    | ~KeymapReady(map) => map
    | ~KeymapRefused(fault) => (
            case+ fault of
            | KeymapTooLong() => keymap_refused("too_long")
            | KeymapMalformed() => keymap_refused("malformed")
            | KeymapWithoutKeys() => keymap_refused("without_keys")
        )

(* More than any map has. *)
#define KEYMAP_BYTES_MAX 4194304

fn keymap_of_file{d:nat}{n:nat}(pf: !FdHeld(d) | fd: int(d), n: int(n)):<1> Keymap =
    if n = 0 then
        keymap_refused("empty")
    else if n > KEYMAP_BYTES_MAX then
        keymap_refused("too_long")
    else let
        val text = bufn_make(n)
        val map = (
            case+ descriptor_read_file(pf | fd, text, n) of
            | FileRead() => keymap_in(text, n)
            | FileShort() => keymap_refused("shorter_than_told")
            | FileUnreadable() => keymap_refused("cannot_read")
        ): Keymap
        val () = bufn_free(text)
    in
        map
    end

fn formats_refused(reason: string):<1> FormatTable = let
    val () = println!("event=buffer_formats status=rejected reason=", reason)
in
    FormatsNone()
end

fn formats_of_file{d:nat}{n:nat}(pf: !FdHeld(d) | fd: int(d), n: int(n)):<1> FormatTable =
    if n = 0 then
        formats_refused("empty")
    else if n > FORMAT_TABLE_BYTES then
        formats_refused("too_long")
    else let
        val bytes = bufn_make(n)
    in
        case+ descriptor_read_file(pf | fd, bytes, n) of
        | FileRead() => FormatsAt(bytes, n)
        | FileShort() => let
                val () = bufn_free(bytes)
            in
                formats_refused("shorter_than_told")
            end
        | FileUnreadable() => let
                val () = bufn_free(bytes)
            in
                formats_refused("cannot_read")
            end
    end

(* What a message leaves to the shell, with the descriptor that came for it. *)
datatype Errand =
    | ErrandKeymap
    | ErrandSend
    | ErrandFormats
    | ErrandUnused

fn errand_run{d:nat}(pf: FdHeld(d) | r: &LinkState >> _, errand: Errand, fd: int(d)):<1> void =
    case+ errand of
    | ErrandKeymap() => let
            val map = keymap_of_file(pf | fd, r.client.file_bytes)
            val () = client_keymap(r.client, map)
        in
            descriptor_close(pf | fd)
        end
    | ErrandFormats() => let
            val formats = formats_of_file(pf | fd, r.client.file_bytes)
            val () = card_formats(r.client, formats)
        in
            descriptor_close(pf | fd)
        end
    | ErrandSend() =>
        if asked_exceeds(r.asked, ASKED_MAX - 1) then let
            val () = println!("event=selection_write status=rejected reason=too_many")
        in
            descriptor_close(pf | fd)
        end else let
            val () = descriptor_unwaiting(pf | fd)
            val () = asked_extended(pf | r.asked, fd, r.client.asked_form)
        in
            selection_send_asked(r.client)
        end
    | ErrandUnused() => descriptor_close(pf | fd)

fn errand_done(r: &LinkState >> _, errand: Errand):<1> void =
    case+ descriptors_take(r.came) of
    | ~TakenOne(pf | fd) => errand_run(pf | r, errand, fd)
    | ~TakenNone() => client_lose(r.client, LostDescriptors())

(* ---- Messages ---- *)

fn undecorated_told(r: &LinkState >> _):<1> void =
    if r.undecorated_told then
        ()
    else let
        val () = r.undecorated_told := true
    in
        println!("event=window_frame status=missing reason=no_server_side_decoration")
    end

(* More steps than a full input has messages and a full queue has events. *)
#define STEPS_MAX 16384

(* Every whole message that there is room to answer. *)
fun link_steps{b:nat} .<b>. (r: &LinkState >> _, now: Instant, left: Budget(b)):<1> void =
    if budget_left(left) > 0 then (
        case+ client_step(r.client, now) of
        | StepIdle() => ()
        | StepBlocked() => ()
        | StepLost() => ()
        | StepDone() => link_steps(r, now, budget_spend(left))
        | StepKeymap() => let
                val () = errand_done(r, ErrandKeymap())
            in
                link_steps(r, now, budget_spend(left))
            end
        | StepSend() => let
                val () = errand_done(r, ErrandSend())
            in
                link_steps(r, now, budget_spend(left))
            end
        | StepFormats() => let
                val () = errand_done(r, ErrandFormats())
            in
                link_steps(r, now, budget_spend(left))
            end
        | StepUnused() => let
                val () = errand_done(r, ErrandUnused())
            in
                link_steps(r, now, budget_spend(left))
            end
        | StepUndecorated() => let
                val () = undecorated_told(r)
            in
                link_steps(r, now, budget_spend(left))
            end
    ) else
        ()

(* ---- The socket ---- *)

fn connection_read{s:nat; k:pos | s + k <= INPUT_BYTES}(
    connection: !Connection,
    input: !InputBytes,
    s: int(s),
    k: int(k),
    came: &Descriptors >> _
):<!wrt> Moved(k) =
    case+ connection of
    | ConnectionClosed() => MOVED_END
    | @ConnectionOpen(pf | fd) => let
            val got = socket_receive(pf | fd, input, s, k, came)
            val () = fold@(connection)
        in
            got
        end

fn connection_write{s:nat; k:pos | s + k <= OUTPUT_BYTES}(
    connection: !Connection,
    output: !OutputBytes,
    s: int(s),
    k: int(k),
    leaving: &Descriptors >> _
):<!wrt> Moved(k) =
    case+ connection of
    | ConnectionClosed() => MOVED_LATER
    | @ConnectionOpen(pf | fd) => let
            val put = socket_send(pf | fd, output, s, k, leaving)
            val () = fold@(connection)
        in
            put
        end

(* The calls one flush makes: a socket that takes the bytes one by one gets the rest later. *)
#define SENDS_MAX 64

fun output_flushed{b:nat} .<b>. (r: &LinkState >> _, left: Budget(b)):<!wrt> void = let
    val @(from, to) = output_waiting(r.client)
in
    if budget_left(left) = 0 then
        ()
    else if from >= to then
        ()
    else if r.unsendable then
        output_sent(r.client, to - from)
    else let
        val put = connection_write(r.connection, r.client.output, from, to - from, r.leaving)
    in
        if put > 0 then let
            val () = output_sent(r.client, put)
        in
            output_flushed(r, budget_spend(left))
        end else if put = MOVED_FAILED then let
            val () = r.unsendable := true
        in
            output_sent(r.client, to - from)
        end else
            ()
    end
end

implement link_flush(r) = output_flushed(r, budget_make(SENDS_MAX))

(* The calls that read in one go: a compositor that never stops talking is heard on after the next frame. *)
#define RECEIVES_MAX 64

(* What it said is read before its silence: a protocol error comes right before the end. *)
fun input_read{b:nat} .<b>. (r: &LinkState >> _, now: Instant, left: Budget(b)):<1> void =
    if client_is_lost(r.client) then
        ()
    else if budget_left(left) = 0 then
        ()
    else let
        val end_now = input_end(r.client)
        val room = INPUT_BYTES - end_now
    in
        if room = 0 then
            ()
        else let
            val got = connection_read(r.connection, r.client.input, end_now, room, r.came)
        in
            if got > 0 then let
                val () = input_came(r.client, got)
                val () = link_steps(r, now, budget_make(STEPS_MAX))
            in
                input_read(r, now, budget_spend(left))
            end else if got = MOVED_END then
                client_lose(r.client, LostClosed())
            else if got = MOVED_FAILED then
                client_lose(r.client, LostSocket())
            else if r.unsendable then
                client_lose(r.client, LostSocket())
            else
                ()
        end
    end

(* ---- What was written while nobody could be told ---- *)

(* CURSOR_SIDE of the logical pixels at that scale, a part of one more than none. *)
fn cursor_pixels(scale: Scale):<> CursorPixels = let
    val pixels = quotient(scale + 4, 5)
in
    if pixels < 1 then
        1
    else if pixels > CURSOR_PIXELS_MAX then
        CURSOR_PIXELS_MAX
    else
        pixels
end

(* The arrow, when the compositor has none and the scale is another: a pool of its own, which goes as soon as
   the buffer over it is made. *)
fn cursor_go(r: &LinkState >> _):<1> void = let
    val scale = cursor_wanted(r.client)
in
    if scale < SCALE_MIN then
        ()
    else if output_is_full(r.client) then
        ()
    else let
        val () = cursor_begun(r.client, scale)
        val side = cursor_pixels(scale)
        val (square | n) = arith_mul_bounded{CURSOR_PIXELS_MAX,CURSOR_PIXELS_MAX}(side, side)
        prval () = mul_pos_pos_pos(square)
    in
        case+ shared_memory_open(n) of
        | ~SharedNone() => println!("event=cursor status=failed reason=no_shared_memory")
        | ~SharedOpen(words, held, pf | at, fd) => let
                val () = cursor_draw(!at, n, side)
                val () = shared_memory_close(words, held | at, n)
                val pool = pool_make(r.client, 4 * n)
            in
                if object_is(pool) then let
                    val () = descriptors_add(pf | r.leaving, fd)
                    val () = cursor_from_pool(r.client, pool, side, scale)
                in
                    pool_drop(r.client, pool)
                end else
                    descriptor_close(pf | fd)
            end
    end
end

(* ---- What is pasted ---- *)

implement link_pasted_here(r, pasted) = let
    val before = r.pasted
    val () = r.pasted := pasted
    val () = pasted_free(before)
in
    client_paste_came(r.client)
end

(* There is nothing to paste, which is told like a paste of no bytes. *)
fn paste_of_nothing(r: &LinkState >> _, which: SelectionName):<1> void = let
    val () = selection_paste_begun(r.client, which)
in
    link_pasted_here(r, PastedNone())
end

fn paste_begin(r: &LinkState >> _, which: SelectionName, now: Instant):<1> void =
    case+ pipe_open() of
    | ~PipeNone() => let
            val () = println!("event=selection_read status=failed reason=no_pipe")
        in
            paste_of_nothing(r, which)
        end
    | ~PipeOpen(from_there, to_here | read_end, write_end) => (
            case+ selection_receive(r.client, which) of
            | ReceiveAsked() => let
                    val () = selection_paste_begun(r.client, which)
                    val () = descriptors_add(to_here | r.leaving, write_end)
                    val before = r.taking
                    val () = r.taking := taking_make(from_there | read_end, now)
                in
                    taking_free(before)
                end
            | ReceiveNothing() => let
                    val () = descriptor_close(from_there | read_end)
                    val () = descriptor_close(to_here | write_end)
                in
                    paste_of_nothing(r, which)
                end
            | ReceiveLater() => let
                    val () = descriptor_close(from_there | read_end)
                in
                    descriptor_close(to_here | write_end)
                end
        )

fn is_taking(taking: !Taking):<> bool =
    case+ taking of
    | TakingNone() => false
    | TakingFrom(_ | _, _, _, _) => true

(* One paste after the other: the next begins when the program has been told of the one before. *)
fn paste_next(r: &LinkState >> _, now: Instant):<1> void =
    if is_taking(r.taking) then
        ()
    else if r.client.paste_came then
        ()
    else if r.client.clipboard.pastes > 0 then
        paste_begin(r, OfClipboard(), now)
    else if r.client.primary.pastes > 0 then
        paste_begin(r, OfPrimary(), now)
    else
        ()

fn pipes_go(r: &LinkState >> _, now: Instant):<1> void = let
    val () = giving_go(r.giving, now)
in
    case+ taking_go(r.taking, now) of
    | ~TakingWaits() => ()
    | ~TakingDone(pasted) => link_pasted_here(r, pasted)
end

(* ---- The end of the connection ---- *)

(* What the compositor says of an error, as much of it as a line of the log has room for. *)
#define NOTE_BYTES_MAX 200

fun note_copied{n,i:nat | i <= n; n <= NOTE_BYTES_MAX}{b:nat | b + n <= INPUT_BYTES} .<n-i>. (
    input: !InputBytes,
    b: int(b),
    n: int(n),
    i: int(i),
    note: !BufN(NOTE_BYTES_MAX + 1)
):<!wrt> void =
    if i < n then let
        val c = bufn_get(input, b + i)
        (* what is no printable letter of ASCII stands as a question mark *)
        val shown = (
            if c = 0 then
                0
            else if c < 32 then
                63
            else if c > 126 then
                63
            else
                c
        ): ByteValue
        val () = bufn_set(note, i, shown)
    in
        note_copied(input, b, n, i + 1, note)
    end else
        ()

fn protocol_error_told(r: &LinkState >> _):<1> void = let
    val at = r.client.error.at
    val bytes = r.client.error.bytes
    val n = (
        if bytes > NOTE_BYTES_MAX then
            NOTE_BYTES_MAX
        else
            bytes
    ): natLte(NOTE_BYTES_MAX)
    val note = bufn_make(NOTE_BYTES_MAX + 1)
    val () = bufn_set_len(note, n)
    val () =
        if at + n <= INPUT_BYTES then
            note_copied(r.client.input, at, n, 0, note)
        else
            ()
    val note = buf_index_close(note)
    val () = buf_terminate(note)
    val () = println!(
        "event=connection status=failed reason=protocol_error object=",
        word_count(r.client.error.object),
        " code=",
        word_count(r.client.error.code),
        " message=",
        buf_cstr(note)
    )
in
    buf_free(note)
end

fn connection_is_open(connection: !Connection):<> bool =
    case+ connection of
    | ConnectionOpen(_ | _) => true
    | ConnectionClosed() => false

fn connection_close(connection: Connection):<!wrt> void =
    case+ connection of
    | ~ConnectionOpen(pf | fd) => descriptor_close(pf | fd)
    | ~ConnectionClosed() => ()

(* Once: the socket is there only until then. *)
fn loss_told(r: &LinkState >> _):<1> void = let
    val () = (
        case+ r.client.lost of
        | LostProtocol() => protocol_error_told(r)
        | LostNot() => ()
        | LostClosed() => ()
        | LostSocket() => ()
        | LostUnreadable() => ()
        | LostDescriptors() => ()
        | LostImport() => ()
    ): void
    val () = println!(
        "event=connection status=lost reason=",
        lost_reason_name(r.client.lost),
        " fallback=window_closes"
    )
    val before = r.connection
    val () = r.connection := ConnectionClosed()
    val () = connection_close(before)
    val came = r.came
    val () = r.came := DescriptorsNone()
    val () = descriptors_free(came)
    val leaving = r.leaving
    val () = r.leaving := DescriptorsNone()
in
    descriptors_free(leaving)
end

fn loss_noticed(r: &LinkState >> _):<1> void =
    if ~client_is_lost(r.client) then
        ()
    else if connection_is_open(r.connection) then
        loss_told(r)
    else
        ()

(* ---- A frame there is no memory for ---- *)

(* Told once: from here on the pauses are all as long. *)
fn frame_retried(r: &LinkState >> _, now: Instant):<1> void =
    case+ client_retry(r.client, now) of
    | RetryNothing() => ()
    | RetryLong() => println!(
            "event=frame_wait status=long reason=no_buffer waited_ms=",
            RETRY_MS_MAX - RETRY_MS_FIRST,
            " fallback=try_every_",
            RETRY_MS_MAX,
            "_ms"
        )

(* ---- One round ---- *)

implement link_go(r) = let
    val now = instant_now()
    (* what waits for the queue or the output to have room comes before what waits in the socket *)
    val () = link_flush(r)
    val () = link_steps(r, now, budget_make(STEPS_MAX))
    val () = input_read(r, now, budget_make(RECEIVES_MAX))
    val () = pipes_go(r, now)
    val () = paste_next(r, now)
    val () = client_settle(r.client)
    val () = frame_retried(r, now)
    val () = cursor_go(r)
    val () = link_flush(r)
    val () = loss_noticed(r)
in
    if events_waiting(r.client) = 0 then
        client_repeat(r.client, now)
    else
        ()
end

(* ---- Waiting ---- *)

fn connection_listened(r: &LinkState):<> Listened =
    case+ r.connection of
    | ConnectionClosed() => listened(~1, ListenRead())
    | ConnectionOpen(_ | fd) => let
            val @(from, to) = output_waiting(r.client)
        in
            if output_is_full(r.client) then
                listened(fd, ListenWrite())
            else if from < to then
                listened(fd, ListenBoth())
            else
                listened(fd, ListenRead())
        end

(* An hour: a wait is never longer than an int of milliseconds can tell. *)
#define WAIT_MS_MAX 3600000

(* The milliseconds until a moment, none of it cut off. *)
fn ms_until(due: Deadline, now: Instant):<> natLte(WAIT_MS_MAX) =
    if due <= now then
        0
    else let
        val left = (due - now + 999999LL) / 1000000LL
    in
        if left <= 3600000LL then
            int_of_llint(left)
        else
            WAIT_MS_MAX
    end

(* A wait of ms milliseconds, below 0 for as long as it takes, that ends when something is due. *)
fn wait_until{ms:int}(ms: int(ms), due: Deadline, now: Instant):<> [r:int] int(r) =
    if due <= 0LL then
        ms
    else let
        val left = ms_until(due, now)
    in
        if ms < 0 then
            left
        else if left < ms then
            left
        else
            ms
    end

(* The places a wait listens at: the connection, the pipe that is read, and those that are written to. *)
#define PLACES 6

implement link_listen(r, wake, ms) = let
    val now = instant_now()
    val ms = wait_until(ms, repeat_due(r.client), now)
    val ms = wait_until(ms, retry_due(r.client), now)
    val ms = wait_until(ms, taking_due(r.taking), now)
    val ms = wait_until(ms, giving_due(r.giving), now)
    var places = @[Listened][PLACES] (listened(~1, ListenRead()))
    val () = places.[0] := connection_listened(r)
    val () = places.[1] := taking_listened(r.taking)
    val () = giving_listened(r.giving, places, 2)
in
    descriptors_listen(places, PLACES, wake, ms)
end

(* ---- Opening ---- *)

(* Ten seconds. *)
#define ANSWER_NANOS 10000000000LL

(* A compositor that talks on without coming so far is given up too. *)
#define ROUNDS_MAX 100000

fn is_reached(r: &LinkState, goal: LinkGoal):<> bool =
    case+ goal of
    | GoalSynced() => client_synced(r.client)
    | GoalConfigured() =>
        if client_synced(r.client) then
            window_configured(r.client)
        else
            false
    | GoalCard() => card_told(r.client)

fun reach_by{b:nat} .<b>. (
    r: &LinkState >> _,
    goal: LinkGoal,
    until: Deadline,
    left: Budget(b)
):<1> bool = let
    val () = link_go(r)
    val now = instant_now()
in
    if is_reached(r, goal) then
        ~client_is_lost(r.client)
    else if client_is_lost(r.client) then
        false
    else if now >= until then
        false
    else if stop_signal_came() then
        false
    else if budget_left(left) = 0 then
        false
    else let
        var wake: Wake = ~1
        (* no action: a wait that failed is one that is over, and the deadline ends the round *)
        val _ = link_listen(r, wake, ms_until(until, now))
    in
        reach_by(r, goal, until, budget_spend(left))
    end
end

implement link_reach(r, goal) =
    reach_by(r, goal, instant_now() + ANSWER_NANOS, budget_make(ROUNDS_MAX))

fn link_over{d:nat}(pf: FdHeld(d) | fd: int(d)):<1> WinLink =
    WIN_LINK(@{
        client = client_make(),
        connection = ConnectionOpen(pf | fd),
        unsendable = false,
        came = DescriptorsNone(),
        leaving = DescriptorsNone(),
        asked = AskedNone(),
        giving = GivingNone(),
        taking = TakingNone(),
        pasted = PastedNone(),
        undecorated_told = false
    })

implement link_close(link) = let
    val+ ~WIN_LINK(r) = link
    val () = client_free(r.client)
    val () = connection_close(r.connection)
    val () = descriptors_free(r.came)
    val () = descriptors_free(r.leaving)
    val () = asked_freed(r.asked)
    val () = giving_free(r.giving)
    val () = taking_free(r.taking)
in
    pasted_free(r.pasted)
end

fn opening_refused(reason: string):<1> void =
    println!("event=platform_open status=rejected reason=", reason)

fn window_opened(r: &LinkState >> _):<1> bool = let
    val () = window_begin(r.client)
in
    if link_reach(r, GoalConfigured()) then let
        val () =
            if window_is_undecorated(r.client) then
                undecorated_told(r)
            else
                ()
        val () =
            if ~window_has_primary(r.client) then
                println!("event=primary_selection status=missing reason=not_offered")
            else
                ()
    in
        true
    end else let
        val () = opening_refused("compositor_gives_no_size")
    in
        false
    end
end

fn client_opened(r: &LinkState >> _):<1> bool = let
    val () = client_begin(r.client)
in
    if ~link_reach(r, GoalSynced()) then let
        val () = opening_refused("compositor_does_not_answer")
    in
        false
    end else
        case+ client_lacking(r.client) of
        | LackingNothing() => window_opened(r)
        | LackingCompositor() => let
                val () = opening_refused("compositor_without_surfaces")
            in
                false
            end
        | LackingMemory() => let
                val () = opening_refused("compositor_without_shared_memory")
            in
                false
            end
        | LackingShell() => let
                val () = opening_refused("compositor_without_windows")
            in
                false
            end
end

fn link_opened(link: WinLink):<1> LinkOpening = let
    val+ @WIN_LINK(r) = link
    val there = client_opened(r)
    val () = fold@(link)
in
    if there then
        LinkReady(link)
    else let
        val () = link_close(link)
    in
        LinkRefused()
    end
end

fn socket_fault_name(fault: SocketFault):<> string =
    case+ fault of
    | SocketUnnamed() => "no_wayland_display"
    | SocketPathTooLong() => "socket_path_too_long"
    | SocketNotMade() => "cannot_make_socket"
    | SocketNotConnected() => "cannot_connect"

(* A variable that is not set is like one that is empty. *)
fn environment_text(name: string):<!ref> string = let
    val value = environment_value(name)
in
    if stropt_is_none(value) then
        ""
    else
        stropt_unsome(value)
end

implement link_open() = let
    (* what is offered goes into pipes other programs read *)
    val () = broken_pipe_watch()
    val directory = environment_text("XDG_RUNTIME_DIR")
in
    case+ socket_open(directory, environment_text("WAYLAND_DISPLAY")) of
    | ~SocketOpen(pf | fd) => link_opened(link_over(pf | fd))
    | ~SocketRefused(fault) => let
            val () = opening_refused(socket_fault_name(fault))
        in
            LinkRefused()
        end
end
