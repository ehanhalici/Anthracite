(* The requests the server refuses: each is one line on the error stream, and the program goes on. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "win_x11/x11.sats"

(* The bytes of the line, with the three digits of each number. *)
#define LINE_BYTES 72

fn push_decimal(line: &Buf >> _, v: ByteValue):<1> void = let
    val () =
        if v >= 100 then
            buf_push(line, CHAR_ZERO + v / 100)
        else
            ()
    val () =
        if v >= 10 then
            buf_push(line, CHAR_ZERO + v / 10 % 10)
        else
            ()
in
    buf_push(line, CHAR_ZERO + v % 10)
end

implement x_error_told(_, error) = let
    var line = buf_make(LINE_BYTES)
    val () = buf_push_cstr(line, "event=x_error status=failed error_code=")
    val () = push_decimal(line, byte_nat(error.error_code))
    val () = buf_push_cstr(line, " request_code=")
    val () = push_decimal(line, byte_nat(error.request_code))
    val () = buf_push(line, CHAR_LF)
    val () = buf_terminate(line)
    (* written at once: the error stream has no buffer *)
    val () = prerr_string(buf_cstr(line))
    val () = buf_free(line)
in
    0
end
