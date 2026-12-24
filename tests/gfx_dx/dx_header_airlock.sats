(* The answers gfx_dx/dx_answer.dats tells apart, as the headers of Direct3D have them; never linked into the app. *)

%{#
#include <windows.h>
#include <d3d11.h>
%}

typedef DxHeaderAnswer = [r:int] int(r)

macdef HEADER_OCCLUDED = $extval(DxHeaderAnswer, "(int)DXGI_STATUS_OCCLUDED")
macdef HEADER_OUT_OF_MEMORY = $extval(DxHeaderAnswer, "(int)E_OUTOFMEMORY")
macdef HEADER_INVALID_ARGUMENT = $extval(DxHeaderAnswer, "(int)E_INVALIDARG")
macdef HEADER_INVALID_CALL = $extval(DxHeaderAnswer, "(int)DXGI_ERROR_INVALID_CALL")
macdef HEADER_UNSUPPORTED = $extval(DxHeaderAnswer, "(int)DXGI_ERROR_UNSUPPORTED")
macdef HEADER_DEVICE_REMOVED = $extval(DxHeaderAnswer, "(int)DXGI_ERROR_DEVICE_REMOVED")
macdef HEADER_DEVICE_HUNG = $extval(DxHeaderAnswer, "(int)DXGI_ERROR_DEVICE_HUNG")
macdef HEADER_DEVICE_RESET = $extval(DxHeaderAnswer, "(int)DXGI_ERROR_DEVICE_RESET")
macdef HEADER_DRIVER_ERROR = $extval(DxHeaderAnswer, "(int)DXGI_ERROR_DRIVER_INTERNAL_ERROR")
