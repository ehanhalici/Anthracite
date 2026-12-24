(* What the keys pressed one after another type: a symbol's own character, or that of a sequence that began
   with a dead accent or the compose key. Pure: what was pressed so far is a value the window keeps. *)
staload "mem.sats"
staload "win/input.sats"
staload "win/key_symbol.sats"
staload "win/typing_state.sats"

typedef Typing = TypingState

(* No sequence has begun. *)
fun typing_none():<> Typing

datatype TypingStep =
    (* the key stands for itself, and typed the bytes counted with it *)
    | TypingDone
    (* the key belongs to a sequence, begun, going on or given up: nothing else is told of it *)
    | TypingHeld

(* One key more. Its UTF-8 bytes go to the start of text. *)
fun typing_key(
    typing: &Typing >> _,
    symbol: KeySymbol,
    state: ModifierState,
    text: !BufN(KEY_TEXT_BYTES)
):<!wrt> [n:nat | n < KEY_TEXT_BYTES] @(TypingStep, int(n))
