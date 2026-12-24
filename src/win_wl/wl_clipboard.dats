(* The selections of the Wayland window: what it offers (win/win.sats), and what other programs ask of it and
   answer it (win/win_events.sats).

   A program says that it offers a selection before it says what is in it, but a Wayland compositor is told of
   the forms with the offer. So the program is asked for the contents at once (AskForm), their first bytes say
   which forms they have, and only then the compositor is told. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "mem.sats"
staload "os_posix/descriptor.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win_wl/win_state.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_descriptor.sats"
staload "win_wl/wl_link.sats"
staload "win_wl/wl_transfer.sats"

fn name_of(which: Selection):<> SelectionName =
    case+ which of
    | SelClipboard() => OfClipboard()
    | SelPrimary() => OfPrimary()

implement plat_own(p, which) = let
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val () = selection_own(link.client, name_of(which))
    val () = fold@(r.link)
in
    fold@(p)
end

implement plat_owns(p, which) = let
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val state = selection_state(link.client, name_of(which))
    val () = fold@(r.link)
    val () = fold@(p)
in
    state.own
end

implement plat_paste(p, which) = let
    val name = name_of(which)
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val state = selection_state(link.client, name)
    val () =
        if state.own then
            selection_paste_own(link.client, name)
        else
            selection_paste(link.client, name)
    val () = fold@(r.link)
in
    fold@(p)
end

(* ---- Answering a request ---- *)

implement plat_request(p) = let
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val request = (
        case+ r.ask of
        | AskNothing() => RequestNothing()
        | AskForm() => RequestForm(r.which)
        | AskOwnPaste() => RequestOwnPaste()
        | AskBytes() => (
                case+ link_pipe_asked(link) of
                | ~PipeAsked(pf | fd, form) => RequestBytes(pf | fd, form)
                | ~PipeNotAsked() => RequestNothing()
            )
    ): RawRequest
    val () = r.ask := AskNothing()
    val () = fold@(r.link)
    val () = fold@(p)
in
    request
end

(* The pipe is closed: the program that asked reads its end. *)
implement plat_request_drop(request) =
    case+ request of
    | ~RequestNothing() => ()
    | ~RequestForm(_) => ()
    | ~RequestOwnPaste() => ()
    | ~RequestBytes(pf | fd, _) => descriptor_close(pf | fd)

(* The eight bytes every PNG file starts with. *)
fn form_of(data: !Buf):<> SelectionForm =
    if buf_has_str_at(data, 0, "\211PNG\r\n\032\n") then
        FormPng()
    else
        FormText()

(* Whether the contents, which are an image or text, are to be had in the form that was asked for. *)
fn is_to_be_had(contents: SelectionForm, asked: SelectionForm):<> bool =
    case+ asked of
    | FormOther() => false
    | FormPng() => (
            case+ contents of
            | FormPng() => true
            | FormText() => false
            | FormOther() => false
        )
    | FormText() => (
            case+ contents of
            | FormText() => true
            | FormPng() => false
            | FormOther() => false
        )

fn giving_begun{d:nat}{c,e:nat | e <= c; c <= SZ_MAX}(
    pf: FdHeld(d) | link: &LinkState >> _,
    fd: int(d),
    bytes: BufN(c),
    e: int(e)
):<1> void =
    if giving_count(link.giving) >= GIVING_MAX then let
        val () = println!("event=selection_write status=rejected reason=too_many")
        val () = bufn_free(bytes)
    in
        descriptor_close(pf | fd)
    end else if e = 0 then let
        val () = bufn_free(bytes)
    in
        descriptor_close(pf | fd)
    end else let
        val () = giving_add(pf | link.giving, fd, bytes, e, instant_now())
    in
        giving_go(link.giving, instant_now())
    end

(* What the window pastes from itself: an image has no text (as in the X11 window). *)
fn contents_as_text(data: !Buf):<1> Pasted =
    case+ form_of(data) of
    | FormPng() => PastedNone()
    | FormOther() => PastedNone()
    | FormText() => let
            val bytes = buf_index_open(buf_clone(data, 0))
            val n = bufn_len(bytes)
        in
            PastedBytes(bytes, n)
        end

(* A copy of the contents goes into the pipe, from now on as fast as it is read. *)
fn bytes_given{d:nat}(pf: FdHeld(d) | link: &LinkState >> _, fd: int(d), data: !Buf):<1> void = let
    val n = buf_len(data)
in
    if n = 0 then
        descriptor_close(pf | fd)
    else let
        val bytes = buf_index_open(buf_clone(data, n))
        val e = bufn_len(bytes)
    in
        giving_begun(pf | link, fd, bytes, e)
    end
end

(* What a KindSelReq asked for is answered with the contents. *)
fn answer(link: &LinkState >> _, request: RawRequest, data: !Buf):<1> void =
    case+ request of
    | ~RequestNothing() => ()
    | ~RequestForm(name) => let
            val () = selection_formed(link.client, name, form_of(data))
            val () = client_settle(link.client)
        in
            link_flush(link)
        end
    | ~RequestOwnPaste() => link_pasted_here(link, contents_as_text(data))
    | ~RequestBytes(pf | fd, form) =>
        if is_to_be_had(form_of(data), form) then
            bytes_given(pf | link, fd, data)
        else
            descriptor_close(pf | fd)

implement plat_reply(p, request, data) = let
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val () = answer(link, request, data)
    val () = fold@(r.link)
in
    fold@(p)
end

(* ---- Reading an answer ---- *)

fn pasted_copied{c:nat}(
    pasted: !Pasted,
    dst: !BufN(c),
    cap: int(c)
):<!wrt> [n:nat | n <= c] int(n) =
    case+ pasted of
    | PastedNone() => 0
    | PastedBytes(bytes, n) =>
        if n <= cap then let
            val () = bufn_copy(dst, 0, bytes, 0, n)
        in
            n
        end else let
            val () = bufn_copy(dst, 0, bytes, 0, cap)
        in
            cap
        end

(* Read once: the bytes are the program's from now on. *)
implement plat_read(p, dst, cap) = let
    val+ @WL_WIN(r) = p
    val+ @WIN_LINK(link) = r.link
    val n = pasted_copied(link.pasted, dst, cap)
    val pasted = link.pasted
    val () = link.pasted := PastedNone()
    val () = pasted_free(pasted)
    val () = fold@(r.link)
    val () = fold@(p)
in
    n
end
