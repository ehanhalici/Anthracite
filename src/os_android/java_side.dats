#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "os_android/java_c.sats"
staload "os_android/java_side.sats"
staload "os_posix/descriptor.sats"
#include "foundation/checked_ix.hats"

(* ---- Descriptors ---- *)

(* No descriptor has more digits than this. *)
#define DIGITS_MAX 7

(* The number the digits from k on make behind v; ~1 when something else is among them. *)
fun number_from{n,k:nat | k <= n; k <= DIGITS_MAX}{v:nat | v < 100000000} .<DIGITS_MAX-k>. (
    text: string(n),
    k: int(k),
    v: int(v)
):<> FdRead =
    if string_is_atend(text, i2sz(k)) then
        (if k > 0 then v else ~1)
    else if k = DIGITS_MAX then
        ~1
    else let
        val c = str_byte(text, k)
    in
        if c < 48 then
            ~1
        else if c > 57 then
            ~1
        else if v >= 10000000 then
            ~1
        else
            number_from(text, k + 1, 10 * v + (c - 48))
    end

implement descriptor_named(name) = let
    val value = environment_value(name)
in
    if stropt_is_none(value) then
        ~1
    else
        number_from(airlock_string(stropt_unsome(value)), 0, 0)
end

implement descriptor_copy(fd) = let
    prval pf = unit_v()
    val copy = os_descriptor_copy(pf | fd, F_DUPFD_CLOEXEC, 0)
in
    if copy >= 0 then let
        prval Some_v(held) = pf
    in
        CopiedAs(held | copy)
    end else let
        prval None_v() = pf
    in
        CopiedNone()
    end
end

implement descriptor_closed(pf | fd) =
    (* no action: the descriptor is gone whatever the answer *)
    seen_int(int_word(os_close(pf | fd)))

macdef TEXTS = "ANTHRACITE_ANDROID_TEXTS"

(* ---- Asking ---- *)

(* A call a signal broke off is made again; an endless row of signals is a failure. *)
#define TRIES 64

(* What a call moved of the n bytes that were left: ~1 when it failed. *)
fn moved{n:nat}(got: ssize_t, n: int(n)):<> [r:int | ~1 <= r; r <= n] int(r) = let
    val k = int_word(g0int2int_ssize_int(got))
in
    if k < 0 then ~1 else if k > n then ~1 else k
end

(* The bytes from o on go out; whether all did. *)
fun sent_from{d:nat}{n,o:nat | o <= n; n <= SZ_MAX}{k:nat} .<n-o,k>. (
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    o: int(o),
    n: int(n),
    tries: int(k)
):<!wrt> bool =
    if o = n then
        true
    else let
        val got = moved(os_send(pf | fd, ptr_add<byte>(bytes, o), i2sz(n - o), MSG_NOSIGNAL), n - o)
    in
        if got > 0 then
            sent_from(pf | fd, bytes, o + got, n, TRIES)
        else if tries = 0 then
            false
        else if errno_now = EINTR then
            sent_from(pf | fd, bytes, o, n, tries - 1)
        else
            false
    end

(* The two numbers Java reads before a text (android/java, Link): what is asked, and how many bytes the text has. *)
#define HEAD_BYTES 8

fn ask_number(what: JavaAsk):<> Nat =
    case+ what of
    | AskLink() => 1
    | AskFolder() => 2
    | AskField() => 3
    | AskKeyboard() => 4
    | AskCopy() => 5
    | AskPaste() => 6
    | AskBehind() => 7

fn head_made{n:nat}(what: JavaAsk, n: int(n)):<1> BufN(HEAD_BYTES) = let
    val head = bufn_make(HEAD_BYTES)
    val () = bufn_set32(head, 0, ask_number(what))
    val () = bufn_set32(head, 1, n)
in
    head
end

(* The head, then the n bytes of the text behind it. *)
fn asked_with{d:nat}{c,n:nat | n <= c; n <= SZ_MAX}(
    pf: !FdHeld(d) | fd: int(d),
    what: JavaAsk,
    text: !BufN(c),
    n: int(n)
):<1> bool = let
    val head = head_made(what, n)
    val headed = sent_from(pf | fd, bufn_ptr(head), 0, HEAD_BYTES, TRIES)
    val () = bufn_free(head)
in
    if headed then
        sent_from(pf | fd, bufn_ptr(text), 0, n, TRIES)
    else
        false
end

fn asked{d:nat}(pf: !FdHeld(d) | fd: int(d), what: JavaAsk, text: !Buf):<1> bool = let
    val () = buf_index_borrow(text)
    val whole = asked_with(pf | fd, what, text, bufn_len(text))
    val () = buf_unindex_borrow(text)
in
    whole
end

implement java_ask(what, text) =
    case+ descriptor_copy(descriptor_named(TEXTS)) of
    | ~CopiedNone() => println!("event=android_ask status=failed reason=no_texts")
    | ~CopiedAs(pf | fd) => let
            val whole = asked(pf | fd, what, text)
            val () = descriptor_closed(pf | fd)
        in
            if whole then
                ()
            else
                println!("event=android_ask status=failed reason=not_sent")
        end

(* ---- What is brought ---- *)

fun received_from{d:nat}{n,o:nat | o <= n; n <= SZ_MAX}{k:nat} .<n-o,k>. (
    pf: !FdHeld(d) | fd: int(d),
    bytes: ptr,
    o: int(o),
    n: int(n),
    tries: int(k)
):<!wrt> bool =
    if o = n then
        true
    else let
        val got =
            moved(os_receive(pf | fd, ptr_add<byte>(bytes, o), i2sz(n - o), MSG_WAITALL), n - o)
    in
        if got > 0 then
            received_from(pf | fd, bytes, o + got, n, TRIES)
        else if got = 0 then
            false
        else if tries = 0 then
            false
        else if errno_now = EINTR then
            received_from(pf | fd, bytes, o, n, tries - 1)
        else
            false
    end

fn received{d,n:nat | n <= BROUGHT_MAX}(
    pf: !FdHeld(d) | fd: int(d),
    n: int(n)
):<1> Option_vt(Buf) = let
    (* one byte more: the text can be ended as a C string *)
    val b = bufn_make(n + 1)
in
    if received_from(pf | fd, bufn_ptr(b), 0, n, TRIES) then let
        val () = bufn_set_len(b, n)
        val text = buf_index_close(b)
        val () = buf_terminate(text)
    in
        Some_vt(text)
    end else let
        val () = bufn_free(b)
    in
        None_vt()
    end
end

implement java_brought(n) =
    case+ descriptor_copy(descriptor_named(TEXTS)) of
    | ~CopiedNone() => None_vt()
    | ~CopiedAs(pf | fd) => let
            val text = received(pf | fd, n)
            val () = descriptor_closed(pf | fd)
        in
            text
        end
