(* What a pressed key of Windows is to the program: pure, so every key can be asked without a window, on every system.

   The answers are those of the X11 window (win_x11/x11_decode.sats) for the same key of the same layout: the letter of a
   shortcut is what the layout has on the key, not where the key is. Two groups there, Latin and Arabic, are two layouts
   here, and what Control gives a key of the Arabic one is the letter of its virtual key, as X11 takes it from the other
   group. *)
staload "foundation/arith.sats"
staload "win/input.sats"
staload "win_win32/event_ring.sats"
staload "win_win32/w32_message.sats"

(* The number Windows gives a key. *)
typedef VirtualKey = natLt(256)

(* Which of the keys that change others are down. *)
typedef HeldKeys = @{
    shift = bool,
    left_control = bool,
    right_control = bool,
    left_alt = bool,
    right_alt = bool
}

(* AltGr is told by Windows as the left Control and the right Alt at once: it is neither of them. *)
fun mods_of(held: HeldKeys):<> Mods
(* The same when the key pressed is itself one of them: what was held before it. *)
fun mods_before(held: HeldKeys, key: VirtualKey):<> Mods

(* A key that types nothing and only changes others, or a lock. Held down it says nothing more. *)
fun is_modifier(key: VirtualKey):<> bool
(* The keys the system acts on itself: Alt with F4 closes the window, Alt with the space bar opens its menu. *)
fun is_for_system(key: VirtualKey):<> bool
(* An input method has taken the key; what comes of it comes as characters. *)
fun is_taken(key: VirtualKey):<> bool

(* What is known of a pressed key: which it is, what is held, the last unit of what it typed, and the unit it types
   without Control and Alt; 0 for none. *)
typedef KeyPressed = @{
    key = VirtualKey,
    mods = Mods,
    typed = Half,
    plain = Half
}

fun key_event(pressed: KeyPressed):<> WindowEvent
(* Characters without a key. *)
fun text_event():<> WindowEvent

(* What a key types while Control is held: the control character of Return and of Tab, 0 for every other one, whose text
   belongs to no document. *)
fun unit_with_control(key: VirtualKey):<> Half
