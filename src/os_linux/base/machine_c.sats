%{#
#include "os_linux/base/machine.cats"
%}

(* The cells of machine_linux.dats, each with the indices and the values it takes. A cell is written and
   read through one type, so a read gives back what a write proved (tools/lint/tcb.toml,
   c_cells_hold_their_writes). *)
staload "os/machine.sats"
staload "os_linux/base/machine_io_c.sats"

(* A count of clock ticks, held at 2^54 (foundation/arith64_strict.hats, Count64). *)
typedef TickCount = [v:nat | v <= 18014398509481984] llint(v)
(* Nanoseconds per clock tick: 10^9 over the ticks per second, 0 past 10^9 of them. *)
stadef TICK_NS_MAX = 1000000000
typedef TickNs = [v:nat | v <= TICK_NS_MAX] llint(v)

fun k_core_word{w,i:nat | w < MACHINE_CORES; i < 16}(
    w: int w,
    i: int i
):<!ref> ullint = "mac#anth_m_core_word"
fun k_set_core_word{w,i:nat | w < MACHINE_CORES; i < 16}(
    w: int w,
    i: int i,
    v: ullint
):<!wrt> void = "mac#anth_m_set_core_word"
fun k_set_word{s,i:nat | s < 8; i < 16}(s: int s, i: int i):<!wrt> ullint = "mac#anth_m_set_word"
fun k_set_set_word{s,i:nat | s < 8; i < 16}(
    s: int s,
    i: int i,
    v: ullint
):<!wrt> void = "mac#anth_m_set_set_word"
(* The /proc/stat tick sums per CPU, written only as TickCount (read_cpu_row, keep_sample). *)
fun k_cpu_busy{t,c:nat | t < 2; c < MACHINE_CPUS}(
    t: int t,
    c: int c
):<!ref> TickCount = "mac#anth_m_cpu_busy"
fun k_set_cpu_busy{t,c:nat | t < 2; c < MACHINE_CPUS}(
    t: int t,
    c: int c,
    v: TickCount
):<!wrt> void = "mac#anth_m_set_cpu_busy"
fun k_cpu_total{t,c:nat | t < 2; c < MACHINE_CPUS}(
    t: int t,
    c: int c
):<!ref> TickCount = "mac#anth_m_cpu_total"
fun k_set_cpu_total{t,c:nat | t < 2; c < MACHINE_CPUS}(
    t: int t,
    c: int c,
    v: TickCount
):<!wrt> void = "mac#anth_m_set_cpu_total"
fun k_set_path_byte{i:nat | i < 1024}(i: int i, c: int):<!wrt> void = "mac#anth_m_set_path_byte"

(* The capability to read what the kernel reports about the machine (machine_linux.dats). *)
dataview KernelIo =
    | KernelIoOpen of ()

(* The byte at i of what the last file read holds. *)
fun k_text{i:nat | i < 262144}(pf: !KernelIo | i: int i):<!ref> int = "mac#anth_m_text"

(* Where a call reads a name or writes its answer. *)
macdef PATH_ROOM = $extval(PathRoom, "anth_path")

fun k_text_room{o:nat | o <= 262144}(off: int o):<> ReadRoom(262144 - o) = "mac#anth_m_text_room"
fun k_set_room{s:nat | s < 8}(s: int s):<> CpuMask = "mac#anth_m_set_room"
fun k_core_room{w:nat | w < MACHINE_CORES}(w: int w):<> CpuMask = "mac#anth_m_core_room"
fun k_tick_ns():<!ref> TickNs = "mac#anth_m_tick_ns"
fun k_set_tick_ns(v: TickNs):<!wrt> void = "mac#anth_m_set_tick_ns"
