(* The keyboard on the screen (win/win.sats): Java has it, and is told what is around the caret. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "foundation/arith.sats"
staload "win/text_field.sats"
staload "win/win.sats"
staload "os_android/java_side.sats"

implement plat_shows_field(p) = true

(* What Java reads before the text of the window: the kind of the field, the showing, and the two ends of the selection. *)
#define HEAD_BYTES 16

implement plat_field(p, field) = let
    val head = bufn_make(HEAD_BYTES)
    val () = bufn_set32(head, 0, field_kind_code(field.kind))
    val () = bufn_set32(head, 1, field.turn)
    val () = bufn_set32(head, 2, field.anchor)
    val () = bufn_set32(head, 3, field.caret)
    var told: Buf = buf_make(64)
    val () = buf_append_range(told, head, 0, HEAD_BYTES)
    val () = bufn_free(head)
    val () = buf_index_borrow(field.text)
    val () = buf_append_whole(told, field.text)
    val () = buf_unindex_borrow(field.text)
    val () = java_ask(AskField(), told)
in
    buf_free(told)
end

(* Asked without a text. *)
fn asked_alone(what: JavaAsk):<1> void = let
    val none = buf_make(1)
    val () = java_ask(what, none)
in
    buf_free(none)
end

implement plat_keyboard_up(p) = asked_alone(AskKeyboard())

implement plat_go_behind(p) = asked_alone(AskBehind())
