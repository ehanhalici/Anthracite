(* The runner of tests/os_win/verify_win_system.py for the rest of src/os_win: argv[1] says what is asked, and the words
   after it of what. Texts are told as hexadecimal digits. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/desktop.sats"
staload "os/diag.sats"
staload "os/files.sats"
staload "os/instance_lock.sats"
staload "os/machine.sats"
staload "os/path_words.sats"
staload "os/process.sats"
staload "os/stop_signal.sats"
staload "os/threads.sats"
staload "os_win/wait.sats"
staload "os_win/instance_lock_c.sats"

fun digit_print(d: int): void = print_char(int2char0(if d < 10 then 48 + d else 87 + d))

fun hex_from{i,n:nat | i <= n} .<n-i>. (b: !Buf, n: int(n), i: int(i)): void =
    if i < n then let
        val v = buf_peek(b, i)
        val () = digit_print(v / 16)
        val () = digit_print(v - 16 * (v / 16))
    in
        hex_from(b, n, i + 1)
    end

fun text_print(text: string): void = let
    val b = need_path(text)
    val () = hex_from(b, buf_len(b), 0)
in
    buf_free(b)
end

(* ---- The command line and the variables ---- *)

fun words_print{n:nat} .<n>. (i: Nat, left: int(n)): void =
    if left > 0 then
        if i < argument_count() then let
            val () = print_string("word=")
            val () = text_print(argument_at(i))
            val () = print_newline()
        in
            words_print(i + 1, left - 1)
        end

fun variable_print(name: string): void = let
    val value = environment_value(name)
in
    if stropt_is_some(value) then let
        val () = print_string("value=")
        val () = text_print(stropt_unsome(value))
    in
        print_newline()
    end else
        println!("none")
end

fun variables_print{n:nat} .<n>. (i: Nat, left: int(n)): void =
    if left > 0 then
        if i < argument_count() then let
            val () = variable_print(argument_at(i))
        in
            variables_print(i + 1, left - 1)
        end

(* ---- The lock ---- *)

fun lock_print(asked: !LockTry): void =
    case+ asked of
    | LockTaken(_) => println!("lock=taken pid=", os_process_number())
    | LockTakenBy(pid) => println!("lock=busy pid=", pid)
    | LockNoFile() => println!("lock=none")

fun lock_done(asked: LockTry): void =
    case+ asked of
    | ~LockTaken(hold) => instance_unlock(hold)
    | ~LockTakenBy(_) => ()
    | ~LockNoFile() => ()

fun seen{k:nat} .<k>. (path: string, left: int(k)): void =
    if left > 0 then
        if not(path_exists(path)) then let
            val _ = thread_pause(1000)
        in
            seen(path, left - 1)
        end

(* Takes the lock at argv[2], says so in the file argv[3], and holds it until the file argv[4] is there. *)
fun lock_asked(): void = let
    val path = argument_at(2)
    val first = instance_lock(path)
    val () = lock_print(first)
    val second = instance_lock(path)
    val () = lock_print(second)
    val () = lock_done(second)
    val () = fileref_flush(stdout_ref)
    val () = effect_free(create_empty_file(argument_at(3)))
    val () = seen(argument_at(4), 60000)
    val () = lock_done(first)
    val again = instance_lock(path)
    val () = lock_print(again)
in
    lock_done(again)
end

(* ---- The ask to end ---- *)

fun stop_waited{k:nat} .<k>. (left: int(k)): bool =
    if stop_signal_came() then
        true
    else if left > 0 then let
        val _ = thread_pause(1000)
    in
        stop_waited(left - 1)
    end else
        false

fun stop_asked(): void = let
    val () = println!("before wake=", stop_wake() = the_null_ptr, " came=", stop_signal_came())
    val () = stop_signal_watch()
    val () = println!("after wake=", stop_wake() = the_null_ptr, " came=", stop_signal_came())
    val () = fileref_flush(stdout_ref)
    val () = effect_free(create_empty_file(argument_at(2)))
in
    println!("stop came=", stop_waited(20000))
end

(* ---- The rest ---- *)

(* A directory for a self test with a tree in it, which is gone when the program has ended. *)
fun temp_asked(): void = let
    val path = buf_make(1024)
    val made = make_temp_dir(path)
    val () = (
        case+ made of
        | ~EffectDone() => print_string("temp=")
        | ~EffectFailed(_) => print_string("no temp=")
    ): void
    val () = text_print(buf_cstr(path))
    val () = print_newline()
    val inner = need_path_in(buf_cstr(path), "sub")
    val () = effect_free(make_dir(buf_cstr(inner)))
    val note = need_path_in(buf_cstr(inner), "note")
    val () = effect_free(create_empty_file(buf_cstr(note)))
    val () = println!("made=", path_exists(buf_cstr(note)))
    val () = variable_print("ANTHRACITE_CONFIG_DIR")
    val () = buf_free(note)
    val () = buf_free(inner)
in
    buf_free(path)
end

(* None of the words is one a program may be started for. *)
fun links_asked{n:nat} .<n>. (i: Nat, left: int(n)): void =
    if left > 0 then
        if i < argument_count() then let
            val () = open_link(argument_at(i))
        in
            links_asked(i + 1, left - 1)
        end

fun fonts_asked(): void = let
    val mono = bufn_make(512)
    val has_mono = mono_font_file(mono, 511)
    val arabic = bufn_make(512)
    val has_arabic = arabic_font_file(arabic, 511)
    val small = bufn_make(512)
    val has_small = mono_font_file(small, 3)

    fun told(name: string, has: bool, room: BufN(512)): void = let
        val b = buf_index_close(room)
        val () = buf_trim_nul(b)
        val () = buf_terminate(b)
        val () = print!(name, "=", has, " ")
        val () = text_print(buf_cstr(b))
        val () = print_newline()
    in
        buf_free(b)
    end

    val () = told("mono", has_mono, mono)
    val () = told("arabic", has_arabic, arabic)
in
    told("small", has_small, small)
end

(* Has the processor for a fifth of a second. *)
fun spin{n:nat} .<n>. (stop: llint, left: int(n)): void =
    if left > 0 then if monotonic_time() < stop then spin(stop, left - 1)

fun spinning(word: ptr): ptr = let
    val () = spin(monotonic_time() + 200000000LL, 2000000000)
in
    word
end

fun machine_asked(): void = let
    val survey = machine_survey()
    val quota = (
        case+ survey.quota of
        | QuotaRead() => "read"
        | QuotaMalformed() => "malformed"
    ): string
    val () = println!(
        "cores=",
        survey.cores,
        " allowed=",
        survey.allowed,
        " quota=",
        quota,
        " share=",
        machine_cache_share(0)
    )
    val () = if survey.cores > 0 then machine_pin_self(0)
    val first = monotonic_time()
    val _ = thread_pause(20000)
    val second = monotonic_time()
    val _ = thread_pause(200)
    val third = monotonic_time()
    val () = println!(
        "pause20ms_ns=",
        second - first,
        " pause200us_ns=",
        third - second,
        " kib=",
        resident_kb()
    )
    var timer: ThreadTimer?
in
    case+ thread_start(spinning, the_null_ptr, timer) of
    | ThreadStarted() => let
            prval () = opt_unsome(timer)
            val _ = thread_pause(100000)
        in
            println!("thread_ns=", thread_time(timer), " of_none=", thread_time(0LL))
        end
    | ThreadRefused() => let
            prval () = opt_unnone(timer)
        in
            println!("thread=refused")
        end
end

fun words_of_system(): void = let
    var path: Buf = need_path("C:\\a\\b/c")
    val () = path_as_written(path)
    val () = buf_terminate(path)
    val () = println!(
        "settings=",
        settings_variable(),
        " folder=[",
        settings_folder(),
        "] path=",
        buf_cstr(path)
    )
in
    buf_free(path)
end

(* One line to each stream: what the C library makes of a line's end, and the one write of the log. *)
fun lines_asked(): void = let
    val () = println!("ş line of the program")
in
    log_warn("test", "event=x", argument_at(2))
end

fun asked(what: string): void =
    if cstr_same(what, "words") then
        words_print(0, 64)
    else if cstr_same(what, "variables") then let
        val () = variables_print(2, 64)
    in
        variables_print(2, 64)
    end else if cstr_same(what, "lock") then
        lock_asked()
    else if cstr_same(what, "stop") then
        stop_asked()
    else if cstr_same(what, "temp") then
        temp_asked()
    else if cstr_same(what, "links") then
        links_asked(2, 64)
    else if cstr_same(what, "fonts") then
        fonts_asked()
    else if cstr_same(what, "machine") then
        machine_asked()
    else if cstr_same(what, "system_words") then
        words_of_system()
    else if cstr_same(what, "lines") then
        lines_asked()
    else
        println!("event=win_system status=failed reason=usage")

implement main0() = asked(argument_at(1))
