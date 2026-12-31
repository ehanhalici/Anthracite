(* The selections of the Android window (win/win.sats). The clipboard is Android's, which holds the text itself: the
   program is asked for what it copied at once, and Java brings what is pasted. The last selected text is this window's
   own, as Android has none. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "os_android/java_side.sats"
staload "win_android/win_state.sats"

implement plat_own(p, which) = let
    val+ @ANDROID_WIN(r) = p
    val () = (
        case+ which of
        | SelClipboard() => let
                val () = r.clipboard.owned := true
            in
                r.clipboard.due := true
            end
        | SelPrimary() => r.primary.owned := true
    ): void
in
    fold@(p)
end

implement plat_owns(p, which) = let
    val+ @ANDROID_WIN(r) = p
    val owns = (
        case+ which of
        | SelClipboard() => r.clipboard.owned
        | SelPrimary() => r.primary.owned
    ): bool
    val () = fold@(p)
in
    owns
end

fn asked_bare(what: JavaAsk):<1> void = let
    val none = buf_make(1)
    val () = java_ask(what, none)
in
    buf_free(none)
end

(* The program itself is asked for its selected text, as another would be. *)
implement plat_paste(p, which) =
    case+ which of
    | SelClipboard() => asked_bare(AskPaste())
    | SelPrimary() => let
            val+ @ANDROID_WIN(r) = p
            val () = r.primary.due := r.primary.owned
        in
            fold@(p)
        end

implement plat_request(p) = let
    val+ @ANDROID_WIN(r) = p
    val told = r.told
    val () = fold@(p)
in
    ANDROID_REQUEST(told)
end

implement plat_request_drop(request) = let
    val+ ~ANDROID_REQUEST(_) = request
in
end

fn pasted_dropped(pasted: Option_vt(Buf)):<!ntm,!ref,!wrt> void =
    case+ pasted of
    | ~None_vt() => ()
    | ~Some_vt(text) => buf_free(text)

fn primary_pasted(p: !Plat, text: Buf):<1> void = let
    val+ @ANDROID_WIN(r) = p
    val was = r.pasted
    val () = r.pasted := Some_vt(text)
    val () = r.primary.paste := true
    val () = fold@(p)
in
    pasted_dropped(was)
end

implement plat_reply(p, request, data) = let
    val+ ~ANDROID_REQUEST(selection) = request
in
    case+ selection of
    | OfClipboard() => java_ask(AskCopy(), data)
    | OfPrimary() => primary_pasted(p, buf_clone(data, 0))
end

(* As much of the text as there is room for. *)
fn text_read{c:nat}(text: Buf, dst: !BufN(c), cap: int(c)):<1> [n:nat | n <= c] int(n) = let
    val text = buf_index_open(text)
    val n = bufn_len(text)
    val k = min(n, cap)
    val () = bufn_copy(dst, 0, text, 0, k)
    val () = bufn_free(text)
    val () =
        if k < n then
            println!("event=clipboard_paste status=cut reason=too_large bytes=", k)
        else
            ()
in
    k
end

implement plat_read(p, dst, cap) = let
    val+ @ANDROID_WIN(r) = p
    val pasted = r.pasted
    val () = r.pasted := None_vt()
    val () = fold@(p)
in
    case+ pasted of
    | ~None_vt() => 0
    | ~Some_vt(text) => text_read(text, dst, cap)
end
