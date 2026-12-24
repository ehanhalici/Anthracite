#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "win/input.sats"
staload "win_x11/x11_decode.sats"

(* The bits of the state word (X11 protocol, KEYBUTMASK). *)
macdef STATE_SHIFT = 0x1u
macdef STATE_CONTROL = 0x4u
macdef STATE_MOD1 = 0x8u

fn mask_held(state: uint, mask: uint):<> bool = g0uint_land(state, mask) <> 0u

implement x11_mods_of(state) =
    @{
        ctrl = mask_held(state, STATE_CONTROL),
        shift = mask_held(state, STATE_SHIFT),
        alt = mask_held(state, STATE_MOD1)
    }
