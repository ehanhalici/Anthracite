staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/tables/opentype_device.sats"

fun wrong_coverage{m:nat}(m: int(m), c: OtCoverageInfo): Option_vt(OtClassDefBoundOf(m)) =
    ot_classdef_bind(m, c)

fun wrong_variation{n:nat}(b: !BufN(n), d: !OtDeviceRead): int = ot_device_pixels_at(b, d, 16)
