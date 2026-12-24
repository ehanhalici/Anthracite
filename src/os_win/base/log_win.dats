(* os/log_out.sats over the error stream of a Windows program. A program with a window often has none: its lines are then
   lost, and nothing else happens. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "os/log_out.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os_win/base/log_c.sats"
#include "foundation/checked_ix.hats"

(* In static storage, so it starts as zeros: a lock nobody has. *)
var log_lock: ptr?

implement log_out_take() = os_log_lock(addr@ log_lock)

implement log_out_give(held | ) = os_log_unlock(held | addr@ log_lock)

fn is_stream(stream: ptr):<> bool =
    if stream = the_null_ptr then
        false
    else
        stream <> INVALID_HANDLE_VALUE

(* A console shows colours when it reads their sequences: it is asked to where it does not yet. *)
fn shows_colours(console: ptr, mode: uint):<!wrt> bool =
    if g0uint_land(mode, ENABLE_VIRTUAL_TERMINAL_PROCESSING) <> 0u then
        true
    else
        int_word(os_console_mode_set(console, g0uint_lor(mode, ENABLE_VIRTUAL_TERMINAL_PROCESSING)))
            <> 0

fn is_console(stream: ptr):<!wrt> bool = let
    var mode: uint?
in
    if os_console_mode(stream, mode) != 0 then let
        prval () = opt_unsome(mode)
    in
        shows_colours(stream, mode)
    end else let
        prval () = opt_unnone(mode)
    in
        false
    end
end

implement log_out_is_terminal(held | ) = let
    val stream = os_stream(STD_ERROR_HANDLE)
in
    if not(is_stream(stream)) then
        false
    else if os_file_type(stream) = FILE_TYPE_CHAR then
        is_console(stream)
    else
        false
end

(* A count beyond what was asked for is no count: nothing was written then. *)
implement log_out_write{l}{n,o,k}(held, bytes | start, count) = let
    val stream = os_stream(STD_ERROR_HANDLE)
in
    if not(is_stream(stream)) then
        0
    else let
        var moved: uint?
    in
        if os_write_log{l}{n,o,k}(bytes | stream, start, i2u(count), moved, the_null_ptr) != 0
        then let
            prval () = opt_unsome(moved)
            val got = int_word(g0uint2int_uint_int(moved))
        in
            if got <= count then got else 0
        end else let
            prval () = opt_unnone(moved)
        in
            0
        end
    end
end
