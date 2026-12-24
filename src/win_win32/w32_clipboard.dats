(* The selections of the Windows window. The clipboard of Windows keeps the data itself: the text of a copy is asked of the
   program at once (KindSelReq) and put there whole, so that it stays when the program ends. The primary selection is known
   to this window alone. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "os/process.sats"
staload "win/win.sats"
staload "win/win_events.sats"
staload "os_win/wide.sats"
staload "win_win32/clip_text.sats"
staload "win_win32/clipboard_c.sats"
staload "win_win32/win_state.sats"
staload "win_win32/window_c.sats"
#include "foundation/checked_ix.hats"
#include "win_win32/w32_status.hats"

(* ---- Asking ---- *)

implement plat_own(p, which) = let
    val+ @W32_WIN(rest, _, _ | at, _) = p
    prval AT_REST(cell) = rest
    val () = (
        case+ which of
        | SelClipboard() => at->selections.clipboard_due := true
        | SelPrimary() => at->selections.primary_owned := true
    ): void
    prval () = rest := AT_REST(cell)
in
    fold@(p)
end

implement plat_owns(p, which) = let
    val+ @W32_WIN(rest, _, _ | at, r) = p
    prval AT_REST(cell) = rest
    val owns = (
        case+ which of
        | SelPrimary() => at->selections.primary_owned
        | SelClipboard() => at->selections.clipboard_due orelse GetClipboardOwner() = r.window
    ): bool
    prval () = rest := AT_REST(cell)
    prval () = fold@(p)
in
    owns
end

implement plat_paste(p, which) = let
    val+ @W32_WIN(rest, _, _ | at, _) = p
    prval AT_REST(cell) = rest
    val () = (
        case+ which of
        | SelClipboard() => at->selections.clipboard_paste := true
        | SelPrimary() => at->selections.primary_due := at->selections.primary_owned
    ): void
    prval () = rest := AT_REST(cell)
in
    fold@(p)
end

implement plat_request(p) = let
    val+ W32_WIN(_, _, _ | _, r) = p
in
    W32_REQUEST(r.told)
end

implement plat_request_drop(request) = let
    val+ ~W32_REQUEST(_) = request
in
end

(* ---- The clipboard, open ---- *)

(* Another program that has the clipboard open keeps it for a moment: it is asked for this often, with this long between. *)
#define OPEN_TRIES 10
#define OPEN_PAUSE_MICROSECONDS 5000

(* Not 0: the clipboard is open. *)
fun clipboard_opened{l:agz}{k:pos} .<k>. (
    rest: !AtRest(l), open: !unit_v >> option_v(ClipboardOpen, r != 0) | window: ptr,
    tries: int(k)
):<1> #[r:int] int(r) = let
    val opened = OpenClipboard(rest, open | window)
in
    if opened <> 0 then
        opened
    else if tries = 1 then
        opened
    else let
        prval None_v() = open
        prval () = open := unit_v()
        (* a sleep that was cut short only asks sooner *)
        val _ = pause_microseconds(OPEN_PAUSE_MICROSECONDS)
    in
        clipboard_opened(rest, open | window, tries - 1)
    end
end

fn refused(what: string, reason: string):<1> void =
    println!(
        "event=clipboard_",
        what,
        " status=rejected reason=",
        reason,
        " error=",
        GetLastError()
    )

(* ---- Copying ---- *)

(* The other programs are told that the old contents go, and this window with them: that is no loss. *)
fn clipboard_emptied{l:agz}(rest: !AtRest(l), open: !ClipboardOpen | at: ptr(l)):<1> void = let
    prval AT_REST(cell) = rest
    val () = at->selections.putting := true
    prval () = rest := AT_REST(cell)
    val () = call_done(int_word(EmptyClipboard(rest, open | (**))))
    prval AT_REST(cell) = rest
    val () = at->selections.putting := false
    prval () = rest := AT_REST(cell)
in
end

(* The clipboard has the memory in place of what it had, or the memory is given back. *)
fn memory_put{l,h:agz}{n:nat}(
    rest: !AtRest(l), memory: GlobalMemory(h, n, false) | at: ptr(l),
    window: ptr,
    format: uint,
    h: ptr(h)
):<1> void = let
    prval open = unit_v()
    val opened = clipboard_opened(rest, open | window, OPEN_TRIES)
in
    if opened = 0 then let
        prval None_v() = open
        val () = refused("copy", "clipboard_busy")
        (* null: it is gone *)
        val _ = GlobalFree(memory | h)
    in
    end else let
        prval Some_v(open) = open
        val () = clipboard_emptied(rest, open | at)
        prval given = memory
        val kept = SetClipboardData(rest, open, given | format, h)
        val () = call_done(int_word(CloseClipboard(rest, open | (**))))
    in
        if ptr_is_null(kept) then let
            prval Some_v(memory) = given
            val () = refused("copy", "not_taken")
            (* null: it is gone *)
            val _ = GlobalFree(memory | h)
        in
        end else let
            prval None_v() = given
        in
        end
    end
end

(* The first n bytes at from go to the clipboard. *)
fn bytes_put{l:agz}{n:pos | n <= SZ_MAX}(
    rest: !AtRest(l) | at: ptr(l),
    window: ptr,
    format: uint,
    from: ptr,
    n: int(n)
):<1> void = let
    val (memory | h) = GlobalAlloc(GMEM_MOVEABLE, i2sz(n))
in
    if ptr_is_null(h) then let
        prval None_v() = memory
    in
        refused("copy", "no_memory")
    end else let
        prval Some_v(memory) = memory
        val (bytes | p) = GlobalLock(memory | h)
    in
        if ptr_is_null(p) then let
            prval None_v() = bytes
            val () = refused("copy", "no_memory")
            (* null: it is gone *)
            val _ = GlobalFree(memory | h)
        in
        end else let
            prval Some_v(bytes) = bytes
            (* it answers p *)
            val _ = global_filled(bytes | p, from, i2sz(n))
            (* 0: nobody has it locked any more *)
            val _ = GlobalUnlock(memory, bytes | h)
        in
            memory_put(rest, memory | at, window, format, h)
        end
    end
end

(* Windows wants the unit of 0 behind the text, which a Wide has. *)
fn wide_put{l:agz}(rest: !AtRest(l) | at: ptr(l), window: ptr, text: !Wide):<1> void = let
    val+ WideOf(units, u) = text
in
    bytes_put(rest | at, window, CF_UNICODETEXT, bufn_ptr(units), 2 * u + 2)
end

fn text_put{l:agz}(rest: !AtRest(l) | at: ptr(l), window: ptr, data: !Buf):<1> void = let
    val lines = text_for_windows(data)
    val wide = wide_of(lines)
    val () = buf_free(lines)
in
    case+ wide of
    | ~WideReady(text) => let
            val () = wide_put(rest | at, window, text)
        in
            wide_free(text)
        end
    | ~WideRefused() => println!("event=clipboard_copy status=rejected reason=text_not_utf8")
end

(* A picture goes there as the bytes of its file, under the name other programs know it by. *)
fn png_put{l:agz}(rest: !AtRest(l) | at: ptr(l), window: ptr, data: !Buf):<1> void =
    case+ wide_of_cstr("PNG") of
    | ~WideRefused() => refused("copy", "format_name")
    | ~WideReady(name) => let
            val format = RegisterClipboardFormatW(wide_ptr(name))
            val () = wide_free(name)
            val n = buf_len(data)
        in
            if format = 0u then
                refused("copy", "no_format")
            else if n > 0 then
                bytes_put(rest | at, window, format, buf_ptr(data), n)
            else
                ()
        end

(* The eight bytes every PNG file starts with. *)
fn is_png(data: !Buf):<> bool = buf_has_str_at(data, 0, "\211PNG\r\n\032\n")

fn clipboard_put(p: !Plat, data: !Buf):<1> void = let
    val+ @W32_WIN(rest, _, _ | at, r) = p
    val () = (
        if is_png(data) then
            png_put(rest | at, r.window, data)
        else
            text_put(rest | at, r.window, data)
    )
in
    fold@(p)
end

(* ---- The primary selection ---- *)

fn primary_dropped(primary: Option_vt(Buf)):<!ntm,!ref,!wrt> void =
    case+ primary of
    | ~None_vt() => ()
    | ~Some_vt(text) => buf_free(text)

fn primary_put(p: !Plat, data: !Buf):<1> void = let
    val copy = buf_clone(data, 0)
    val+ @W32_WIN(rest, _, _ | at, r) = p
    val was = r.primary
    val () = r.primary := Some_vt(copy)
    prval AT_REST(cell) = rest
    val () = at->selections.primary_paste := true
    prval () = rest := AT_REST(cell)
    prval () = fold@(p)
in
    primary_dropped(was)
end

fn primary_read{c:nat | c <= SZ_MAX}(
    p: !Plat,
    dst: !BufN(c),
    cap: int(c)
):<1> [n:nat | n <= c] int(n) = let
    val+ @W32_WIN(_, _, _ | _, r) = p
    val text = r.primary
    val () = r.primary := None_vt()
    prval () = fold@(p)
in
    case+ text of
    | ~None_vt() => 0
    | ~Some_vt(text) => let
            val @(_, n) = text_from_windows(text, dst, cap)
            val () = buf_free(text)
        in
            n
        end
end

implement plat_reply(p, request, data) = let
    val+ ~W32_REQUEST(selection) = request
in
    case+ selection of
    | OfClipboard() => clipboard_put(p, data)
    | OfPrimary() => primary_put(p, data)
end

(* ---- Pasting ---- *)

(* The text on the clipboard as it lies there, at most room bytes of it, and how many of them are its units: None when
   there is no text, which is nothing to tell of. *)
datavtype ClipUnits =
    | ClipNone
    | {m,u:nat | 2 * u <= m; m <= SZ_MAX} ClipUnits of (BufN(m), int(u))

(* The bytes of the memory that can matter: no more than there are, and than there is room for. *)
fn bytes_within{n,c:nat}(n: size_t(n), room: int(c)):<> [k:nat | k <= n; k <= c] int(k) =
    if n <= i2sz(room) then sz2i(n) else room

fn units_of_memory{h:agz}{n,c:nat | c + 2 <= SZ_MAX}(
    memory: !GlobalMemory(h, n, false) | h: ptr(h),
    room: int(c)
):<1> ClipUnits = let
    val k = bytes_within(GlobalSize(memory | h), room)
    val (bytes | p) = GlobalLock(memory | h)
in
    if ptr_is_null(p) then let
        prval None_v() = bytes
        val () = refused("paste", "not_readable")
    in
        ClipNone()
    end else let
        prval Some_v(bytes) = bytes
        val units = bufn_make(k + 2)
        (* it answers where the bytes went *)
        val _ = global_copied(bytes | bufn_ptr(units), p, i2sz(k))
        (* 0: nobody has it locked any more *)
        val _ = GlobalUnlock(memory, bytes | h)
        val u = units_before_zero(units, k)
    in
        ClipUnits(units, u)
    end
end

fn units_asked{l:agz}{c:nat | c + 2 <= SZ_MAX}(
    rest: !AtRest(l), open: !ClipboardOpen | room: int(c)
):<1> ClipUnits = let
    val (lent | h) = GetClipboardData(rest, open | CF_UNICODETEXT)
in
    if ptr_is_null(h) then let
        prval None_v() = lent
    in
        ClipNone()
    end else let
        prval Some_v(both) = lent
        prval (memory, back) = both
        val units = units_of_memory(memory | h, room)
        prval () = back(memory)
    in
        units
    end
end

fn clipboard_units{c:nat | c + 2 <= SZ_MAX}(p: !Plat, room: int(c)):<1> ClipUnits = let
    val+ @W32_WIN(rest, _, _ | _, r) = p
    prval open = unit_v()
    val opened = clipboard_opened(rest, open | r.window, OPEN_TRIES)
in
    if opened = 0 then let
        prval None_v() = open
        prval () = fold@(p)
        val () = refused("paste", "clipboard_busy")
    in
        ClipNone()
    end else let
        prval Some_v(open) = open
        val units = units_asked(rest, open | room)
        val () = call_done(int_word(CloseClipboard(rest, open | (**))))
        prval () = fold@(p)
    in
        units
    end
end

(* A byte of UTF-8 is at most one unit, and a line end is one byte here and two units there: four bytes for each byte of
   room are never too few, and more would not fit. *)
fn room_for_units{c:nat | c <= SZ_MAX}(cap: int(c)):<> [k:nat | k + 2 <= SZ_MAX] int(k) =
    if cap <= SZ_MAX_VALUE / 8 then
        4 * cap + 4
    else
        SZ_MAX_VALUE - 2

fn units_read{m,u:nat | 2 * u <= m; m <= SZ_MAX}{c:nat | c <= SZ_MAX}(
    units: !BufN(m),
    u: int(u),
    dst: !BufN(c),
    cap: int(c)
):<1> [n:nat | n <= c] int(n) = let
    var text: Buf = buf_make(u)
    val () =
        if text_of_wide(units, u, text) then
            ()
        else
            println!("event=clipboard_paste status=changed reason=not_utf16 with=U+FFFD")
    val @(taken, n) = text_from_windows(text, dst, cap)
    val () = buf_free(text)
    val () = (
        case+ taken of
        | TextWhole() => ()
        | TextCut() => println!("event=clipboard_paste status=cut reason=too_large bytes=", n)
    ): void
in
    n
end

fn clipboard_read{c:nat | c <= SZ_MAX}(
    p: !Plat,
    dst: !BufN(c),
    cap: int(c)
):<1> [n:nat | n <= c] int(n) =
    case+ clipboard_units(p, room_for_units(cap)) of
    | ~ClipNone() => 0
    | ~ClipUnits(units, u) => let
            val n = units_read(units, u, dst, cap)
            val () = bufn_free(units)
        in
            n
        end

implement plat_read(p, dst, cap) = let
    val room = bufn_capacity(dst)
    val+ W32_WIN(_, _, _ | _, r) = p
in
    case+ r.told of
    | OfClipboard() => clipboard_read(p, dst, room)
    | OfPrimary() => primary_read(p, dst, room)
end
