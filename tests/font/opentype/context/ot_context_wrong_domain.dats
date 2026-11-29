#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context.sats"

extern fun substitute(action: OtContextActionRead(1)): void

fun cannot_substitute{n:pos}(positioning: OtContextMatchOf(2, n), font: !Buf): void =
    substitute(ot_context_action(font, positioning, 0))
