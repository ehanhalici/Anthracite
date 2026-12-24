(* os/desktop.sats over the programs a desktop of POSIX systems has (fc-list, fc-match, xdg-open). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/answers.sats"
staload "os/desktop.sats"
staload "os_posix/desktop_c.sats"
#include "foundation/checked_ix.hats"

implement open_link(url) = os_open_url(url)

implement mono_font_file(dst, n) =
    answered_flag("mono_font_file", int_word(os_fc_font(bufn_ptr(dst), n))) = 1

implement arabic_font_file(dst, n) =
    answered_flag("arabic_font_file", int_word(os_fc_arabic_font(bufn_ptr(dst), n))) = 1
