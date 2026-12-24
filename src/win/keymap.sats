(* The keyboard's map as text (xkb_keymap, format xkb_v1): which symbol a key gives at each level of each of
   its layouts, and which modifiers choose the level. The text comes from outside the program, so any bytes
   are read to an end: into a map, or into the reason there is none. *)
staload "mem.sats"
staload "win/key_symbol.sats"
staload "win/keymap_state.sats"

vtypedef Keymap = KeymapState

(* The number a key has in the map: 8 more than the kernel's, which is the one a Wayland compositor tells. *)
stadef KEY_CODES = 1024
typedef KeyCode = [k:nat | k < KEY_CODES] int(k)

datatype KeymapFault =
    (* longer than a map can be *)
    | KeymapTooLong
    (* it ends or breaks off where the grammar goes on *)
    | KeymapMalformed
    (* read to its end, but no key of it gives a symbol *)
    | KeymapWithoutKeys

datavtype KeymapRead =
    | KeymapReady of Keymap
    | KeymapRefused of KeymapFault

fun keymap_read{m,n:nat | n <= m}(text: !BufN(m), n: int(n)):<1> KeymapRead
(* The map of a keyboard with the letters of the United States: what is used when there is no other. *)
fun keymap_us():<1> Keymap
fun keymap_free(map: Keymap):<1> void

(* The symbol of a key under the modifiers, in the layout of that number (a number beyond the key's layouts
   wraps around, as xkb does); 0 when the key gives none. *)
fun keymap_symbol(map: !Keymap, key: KeyCode, state: ModifierState, layout: Nat):<> KeySymbol
(* Whether the key goes on typing while it is held. *)
fun keymap_repeats(map: !Keymap, key: KeyCode):<> bool
