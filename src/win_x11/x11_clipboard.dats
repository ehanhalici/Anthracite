(* The selections of the X11 window: what it offers (win/win.sats), and the requests and answers of other
   programs (win/win_events.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "win_x11/win_state.sats"
staload "win_x11/x11.sats"
staload "win_x11/x11_selection.sats"
#include "foundation/checked_ix.hats"
#include "win_x11/x11_status.hats"

(* The atom of a selection. *)
fn selection_atom(prim: ulint, clip: ulint, which: Selection):<> ulint =
    case+ which of
    | SelPrimary() => prim
    | SelClipboard() => clip

implement plat_own(p, which) = let
    val+ X11_WIN(r) = p
    val sel = selection_atom(r.prim, r.clip, which)
in
    x_done(int_word(XSetSelectionOwner(r.dpy, sel, r.win, CurrentTime)))
end

implement plat_owns(p, which) = let
    val+ X11_WIN(r) = p
in
    XGetSelectionOwner(r.dpy, selection_atom(r.prim, r.clip, which)) = r.win
end

implement plat_paste(p, which) = let
    val+ X11_WIN(r) = p
    val sel = selection_atom(r.prim, r.clip, which)
in
    x_done(int_word(XConvertSelection(r.dpy, sel, r.forms.utf8, r.prop, r.win, CurrentTime)))
end

(* ---- Answering a request ----------------------------------------------------------- *)

implement plat_request(p) = let
    val+ X11_WIN(r) = p
in
    X11_REQUEST(r.ask)
end

implement plat_request_drop(request) = let
    val+ ~X11_REQUEST(_) = request
in
end

(* The contents, whole, told as kind. *)
fn contents_put(dpy: ptr, w: ulint, property: ulint, kind: ulint, data: !Buf):<!wrt> void =
    x_done(int_word(x_bytes_put(
        dpy,
        w,
        property,
        kind,
        8,
        PropModeReplace,
        buf_ptr(data),
        buf_len(data)
    )))

(* The first n atoms of the list. *)
fn atoms_put{m,n:nat | n <= m}(
    dpy: ptr,
    w: ulint,
    property: ulint,
    list: &(@[ulint][m]),
    n: int(n)
):<!wrt> void =
    x_done(int_word(x_atoms_put(dpy, w, property, XA_ATOM, 32, PropModeReplace, list, n)))

fn forms_put(
    dpy: ptr,
    w: ulint,
    property: ulint,
    forms: &FormAtoms,
    contents: SelectionContents
):<!wrt> void = let
    var list = @[ulint][FORMS_MAX] (None)
    val n = x11_forms_of(forms, contents, list)
in
    atoms_put(dpy, w, property, list, n)
end

fn time_put(dpy: ptr, w: ulint, property: ulint, time: &ulint):<!wrt> void =
    x_done(int_word(x_number_put(dpy, w, property, XA_INTEGER, 32, PropModeReplace, time, 1)))

(* What was asked for goes into the property of the one who asks. Where it is: the property, or None when
   the contents have no such form. *)
fn answer_put(
    dpy: ptr,
    ask: &SelectionAsk,
    property: ulint,
    forms: &FormAtoms,
    data: !Buf
):<!wrt> ulint = let
    val contents = x11_contents_of(data)
in
    case+ x11_answer_of(forms, contents, ask.target) of
    | AnswerForms() => let
            val () = forms_put(dpy, ask.requestor, property, forms, contents)
        in
            property
        end
    | AnswerTime() => let
            val () = time_put(dpy, ask.requestor, property, ask.time)
        in
            property
        end
    | AnswerUtf8() => let
            val () = contents_put(dpy, ask.requestor, property, forms.utf8, data)
        in
            property
        end
    | AnswerLatin() => let
            val () = contents_put(dpy, ask.requestor, property, forms.latin, data)
        in
            property
        end
    | AnswerPng() => let
            val () = contents_put(dpy, ask.requestor, property, forms.png, data)
        in
            property
        end
    | AnswerRefused() => None
end

(* The one who asked is told where the answer is; None: there is none. *)
fn answer_told(dpy: ptr, ask: &SelectionAsk, property: ulint):<!wrt> void = let
    var event: XSelectionTold?
    val () = event.xselection.type := SelectionNotify
    val () = event.xselection.serial := 0UL
    val () = event.xselection.send_event := 0
    val () = event.xselection.display := dpy
    val () = event.xselection.requestor := ask.requestor
    val () = event.xselection.selection := ask.selection
    val () = event.xselection.target := ask.target
    val () = event.xselection.property := property
    val () = event.xselection.time := ask.time
    val () = x_done(int_word(XSendEvent(dpy, ask.requestor, False, 0L, event)))
in
    x_done(int_word(XFlush(dpy)))
end

(* A request of an old program names no property: the answer goes to the one named as its target. *)
implement plat_reply(p, request, data) = let
    val+ @X11_REQUEST(ask) = request
    val+ @X11_WIN(r) = p
    val property = (
        if ask.property = None then
            ask.target
        else
            ask.property
    ): ulint
    val put = answer_put(r.dpy, ask, property, r.forms, data)
    val () = answer_told(r.dpy, ask, put)
    val () = fold@(p)
in
    free@(request)
end

(* ---- Reading an answer ------------------------------------------------------------- *)

(* What is read of a property, in words of four bytes: 4 MiB. *)
macdef PROPERTY_WORDS = 1048576L

(* Asks for the property, whatever its type; its bytes are lent at data, when it has any. *)
fn property_asked(
    pf: !unit_v >> option_v(PropertyHeld(l, f, i), l > null) | dpy: ptr,
    win: ulint,
    property: ulint,
    format: &Int >> int(f),
    items: &size_t >> size_t(i),
    data: &ptr >> ptr(l)
):<!wrt> #[f:int; i:nat; l:agez] Int = let
    var kind: ulint = None
    var rest: ulint = 0UL
in
    int_word(XGetWindowProperty(
        pf | dpy,
        win,
        property,
        0L,
        PROPERTY_WORDS,
        True,
        AnyPropertyType,
        kind,
        format,
        items,
        rest,
        data
    ))
end

(* The bytes of the property, as many as dst has room for; the property is gone from the window. *)
fn property_take{c:nat | c <= SZ_MAX}(
    dpy: ptr,
    win: ulint,
    property: ulint,
    dst: !BufN(c),
    room: int(c)
):<!wrt> [n:nat | n <= c] int(n) = let
    var format: Int = 0
    var items: size_t = i2sz(0)
    var data: ptr = the_null_ptr
    prval pf = unit_v()
    val status = property_asked(pf | dpy, win, property, format, items, data)
in
    if ptr_is_null(data) then let
        prval None_v() = pf
    in
        0
    end else let
        prval Some_v(held) = pf
        val taken = (
            if status = Success then let
                val n = x11_property_bytes(format, items, room)
                (* no outcome: it answers dst *)
                val _ = x_property_copy(held | bufn_ptr(dst), data, i2sz(n))
            in
                n
            end else
                0
        ): [n:nat | n <= c] int(n)
        val () = x_done(int_word(x_property_free(held | data)))
    in
        taken
    end
end

implement plat_read(p, dst, cap) = let
    val+ X11_WIN(r) = p
    val room = bufn_capacity(dst)
in
    if room = 0 then
        0
    else if r.ask.property = None then
        0
    else
        property_take(r.dpy, r.win, r.ask.property, dst, room)
end
