#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os_android/java_side.sats"
staload "os_posix/descriptor.sats"
staload "win_android/android_link.sats"
staload "win_android/android_message.sats"
staload "win_android/native_window.sats"
staload "win_android/window_c.sats"
#include "foundation/checked_ix.hats"

(* ---- Opening ---- *)

fn refused(reason: string):<1> LinkOpening = let
    val () = println!("event=platform_open status=rejected reason=", reason)
in
    LinkRefused()
end

implement link_open() =
    case+ descriptor_copy(descriptor_named("ANTHRACITE_ANDROID_MESSAGES")) of
    | ~CopiedNone() => refused("no_android_messages")
    | ~CopiedAs(messages | m) => (
            case+ descriptor_copy(descriptor_named("ANTHRACITE_ANDROID_WINDOWS")) of
            | ~CopiedNone() => let
                    val () = descriptor_closed(messages | m)
                in
                    refused("no_android_windows")
                end
            | ~CopiedAs(windows | w) =>
                LinkReady(ANDROID_LINK(messages, windows | m, w, bufn_make(MESSAGE_BYTES)))
        )

(* ---- Messages ---- *)

(* A call a signal broke off is made again; an endless row of signals is a failure. *)
#define TRIES 64

fun received{d:nat}{k:nat} .<k>. (
    pf: !FdHeld(d) | fd: int(d),
    message: !BufN(MESSAGE_BYTES),
    tries: int(k)
):<1> LinkNews = let
    val got = os_receive(pf | fd, bufn_ptr(message), i2sz(MESSAGE_BYTES), MSG_DONTWAIT)
in
    if got = i2ssz(MESSAGE_BYTES) then
        NewsTold(told_of(message))
    else if got > i2ssz(0) then
        NewsTold(ToldNonsense())
    else if got = i2ssz(0) then
        NewsEnd()
    else let
        val why = errno_now
    in
        if why = EAGAIN then
            NewsNothing()
        else if tries = 0 then
            NewsEnd()
        else if why = EINTR then
            received(pf | fd, message, tries - 1)
        else
            NewsEnd()
    end
end

implement link_next(link) = let
    val+ @ANDROID_LINK(messages, _ | m, _, message) = link
    val news = received(messages | m, message, TRIES)
in
    fold@(link);
    news
end

implement link_listens(link) = let
    val+ ANDROID_LINK(_, _ | m, _, _) = link
in
    m
end

implement link_let_go(link) = let
    val+ @ANDROID_LINK(messages, _ | m, _, _) = link
    (* no action: when the Java side is gone nobody waits *)
    val _ = os_send_text(messages | m, "g", i2sz(1), MSG_NOSIGNAL)
in
    fold@(link)
end

(* ---- Windows ---- *)

implement window_release(held | window) = ANativeWindow_release(held | window)

(* It was sent before the message that tells of it, so this does not wait either. *)
fn window_received{d:nat}(pf: !FdHeld(d) | fd: int(d)):<1> WindowTaken = let
    var window: ptr = the_null_ptr
    prval held = unit_v()
    val got = os_window_receive(pf, held | fd, window, i2sz(ADDRESS_BYTES), MSG_DONTWAIT)
in
    if got = i2ssz(ADDRESS_BYTES) then let
        prval Some_v(held) = held
    in
        WindowTaken(held | window)
    end else let
        prval None_v() = held
    in
        WindowMissing()
    end
end

implement link_window(link) = let
    val+ @ANDROID_LINK(_, windows | _, w, _) = link
    val taken = window_received(windows | w)
in
    fold@(link);
    taken
end

implement link_close(link) = let
    val+ ~ANDROID_LINK(messages, windows | m, w, message) = link
    val () = descriptor_closed(messages | m)
    val () = descriptor_closed(windows | w)
in
    bufn_free(message)
end

(* ---- The Java side ---- *)

fn window_sent{d:nat}{l:agz}(
    pf: !FdHeld(d), held: WindowHeld(l) | fd: int(d),
    window: ptr(l)
):<!wrt> bool = let
    var place: ptr(l) = window
    val sent = os_window_send(pf, held | fd, place, i2sz(ADDRESS_BYTES), MSG_NOSIGNAL)
in
    if sent = i2ssz(ADDRESS_BYTES) then let
        prval None_v() = held
    in
        true
    end else let
        prval Some_v(held) = held
        val () = ANativeWindow_release(held | window)
    in
        false
    end
end

implement window_give(env, surfaces, surface) =
    case+ descriptor_copy(surfaces) of
    | ~CopiedNone() => false
    | ~CopiedAs(pf | fd) => let
            val (held | window) = ANativeWindow_fromSurface(env, surface)
        in
            if ptr_is_null(window) then let
                prval None_v() = held
                val () = descriptor_closed(pf | fd)
            in
                false
            end else let
                prval Some_v(held) = held
                val sent = window_sent(pf, held | fd, window)
                val () = descriptor_closed(pf | fd)
            in
                sent
            end
        end
