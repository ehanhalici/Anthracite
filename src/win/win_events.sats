(* The raw event reads of a Plat. A raw outside-world face (tools/lint/ats_modules.py RAW_FACES, M005):
   only src/ingress imports it, where ingress_next_event decodes each event once into a typed Event;
   the rest of the program never sees a raw event. Implemented by the window backend. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/instant.sats"
staload "win/input.sats"
staload "win/event_words.sats"
staload "win/system_news.sats"
staload "win/win.sats"
#if defined(ANTHRACITE_WIN_WL)
#then
staload STATE = "win_wl/win_state.sats"
#elif defined(ANTHRACITE_WIN_WIN32)
#then
staload STATE = "win_win32/win_state.sats"
#elif defined(ANTHRACITE_WIN_ANDROID)
#then
staload STATE = "win_android/win_state.sats"
#else
staload STATE = "win_x11/win_state.sats"

#endif

(* One event as the window system told it, in the program's words: each number as its gate read it
   (win/event_words.sats), so one out of its field's range is the reject value here. A field the kind
   does not have is 0, and no button. *)
typedef RawEvent = @{
    kind = EvKind,
    (* where the pointer is; the new width and height of a KindResize *)
    x = PxRead,
    y = PxRead,
    button = ButtonRead,
    mods = Mods,
    (* the KeyId of a KindKey (win/input.sats), and its letter or digit in lower case *)
    key = KeyCodeRead,
    letter = KeyCharRead
}

(* Takes the next event; it waits for one when none is queued. The three reads below are of the event
   taken last. *)
fun plat_next(p: !Plat):<1> RawEvent
(* The bytes the key of a KindKey typed, and how many they are. *)
fun plat_key_text(p: !Plat):<1> @(BufN(KEY_TEXT_BYTES), TextCount(KEY_TEXT_BYTES))

(* What a KindSystem tells. *)
fun plat_news(p: !Plat):<1> SystemNews

(* What a KindSelReq asks for: answered once with the whole contents of data, or dropped. *)
vtypedef RawRequest = $STATE.WinRequest

fun plat_request(p: !Plat):<1> RawRequest
fun plat_reply(p: !Plat, request: RawRequest, data: !Buf):<1> void
fun plat_request_drop(request: RawRequest):<1> void
(* The bytes a KindSelNotify brings go to dst: at most cap, 0 when none. *)
fun plat_read{c:nat}(p: !Plat, dst: !BufN(c), cap: int(c)):<1> [n:nat | n <= c] int(n)

(* Events queued and ready to read; 0 when a termination signal was received. *)
fun plat_pending(p: !Plat):<1> [n:nat] int(n)
(* Events ready (>= 0), or ~1 when the wait failed (the caller logs it). *)
fun plat_wait(p: !Plat, ms: WaitMs):<1> [r:int | r >= ~1] int(r)
