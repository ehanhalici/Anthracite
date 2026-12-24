(* The runner of tests/os/verify_desktop.py: argv[1] is "mono" or "arabic" with the bytes of the room, or
   "open" with an address. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "os/desktop.sats"
staload "support/test_os_airlock.sats"
#include "foundation/checked_ix.hats"

#define ROOM 512

fn font(arabic: bool, room: Int): void =
    if room >= 0 then (
        if room <= ROOM then let
            val dst = bufn_make(ROOM)
            val () = bufn_set(dst, 0, 0)
            val found = (
                if arabic then
                    arabic_font_file(dst, room)
                else
                    mono_font_file(dst, room)
            ): bool
            val name = buf_index_close(dst)
            val () = println!("found=", found, " file=[", buf_cstr(name), "]")
        in
            buf_free(name)
        end else
            ()
    ) else
        ()

implement main0(argc, argv) =
    if argc = 3 then let
        val what = argv[1]
        val word = argv[2]
    in
        if cstr_same(what, "open") then let
            val () = open_link(word)
        in
            println!("asked")
        end else
            font(cstr_same(what, "arabic"), int_word(c_atoi(word)))
    end else
        println!("event=desktop status=failed reason=usage")
