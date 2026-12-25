(* What the test of the objects of Direct3D asks of them and of Windows for itself; never linked into the app. *)
staload "gfx_dx/dx_device.sats"

%{#
#include <windows.h>
#include <psapi.h>
#include <string.h>
#include <d3d11.h>
#include <dxgi1_2.h>
%}

(* One reference more and one less, each telling how many there are then. Every object a device made and that is not
   gone yet holds one of the device. *)
fun reference_added(device: ptr): uint = "mac#IUnknown_AddRef"
fun reference_dropped(device: ptr): uint = "mac#IUnknown_Release"
(* The address of the device. *)
fun device_address(
    to: &ptr? >> ptr,
    device: &DxDevice,
    bytes: size_t(sizeof(ptr))
): ptr = "mac#memcpy"

typedef CommittedBytes = $extype_struct "PROCESS_MEMORY_COUNTERS" of {
    PagefileUsage = ullint
}

fun memory_counters(
    process: ptr,
    to: &CommittedBytes? >> CommittedBytes,
    bytes: uint
): int = "mac#K32GetProcessMemoryInfo"

(* ---- Another Present ----

   An object of COM begins with the address of the table of its calls, so a chain that is given another table answers what
   the test wants to hear. *)
typedef PresentCall = (ptr, uint, uint) -<fun1> int

typedef ChainCalls = $extype_struct "IDXGISwapChain1Vtbl" of {
    Present = PresentCall
}

(* The address of the chain. *)
fun chain_address(to: &ptr? >> ptr, chain: &DxChain, bytes: size_t(sizeof(ptr))): ptr = "mac#memcpy"
(* The address at the start of what lies at from. *)
fun address_read(to: &ptr? >> ptr, from: ptr, bytes: size_t(sizeof(ptr))): ptr = "mac#memcpy"
fun address_written(to: ptr, from: &ptr, bytes: size_t(sizeof(ptr))): ptr = "mac#memcpy"
fun calls_read(
    to: &ChainCalls? >> ChainCalls,
    from: ptr,
    bytes: size_t(sizeof(ChainCalls))
): ptr = "mac#memcpy"
fun calls_written(to: ptr, from: &ChainCalls, bytes: size_t(sizeof(ChainCalls))): ptr = "mac#memcpy"
(* bytes of the table at from, which is longer than the calls of the header: the driver's own come behind them. *)
fun table_read{n:nat}(to: ptr, from: ptr, bytes: size_t(n)): ptr = "mac#memcpy"
