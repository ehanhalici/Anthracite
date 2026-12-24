%{#
#include "os_linux/base/machine.cats"
%}

(* What Linux is asked about the machine, as it answers. Only the block of machine_linux.dats that turns
   each answer into a typed one imports this. *)
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"

(* A C long, whatever it holds. *)
typedef Long = [v:int | I64_MIN <= v; v <= I64_MAX] llint(v)

fun k_text{i:nat | i < 262144}(i: int i):<!ref> int = "mac#anth_m_text"
fun k_open_path():<!wrt> I32 = "mac#anth_m_open_path"
fun k_read_text{o,n:nat | o + n <= 262144}(
    fd: int,
    off: int o,
    n: int n
):<!wrt> I32 = "mac#anth_m_read_text"
fun k_close(fd: int):<!wrt> void = "mac#anth_m_close"
fun k_getaffinity{s:nat | s < 8}(s: int s):<!wrt> int = "mac#anth_m_getaffinity"
fun k_getcpu():<!ref> int = "mac#anth_m_getcpu"
fun k_clk_tck():<!ref> Long = "mac#anth_m_clk_tck"
fun k_l2_bytes():<!ref> Long = "mac#anth_m_l2_bytes"
