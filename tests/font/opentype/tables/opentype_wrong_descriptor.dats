staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/tables/opentype_device.sats"

fun wrong_coverage{n:nat}(b: !BufN(n), c: OtCoverageInfo): int = ot_classdef_value_n(b, c, 0)

fun wrong_variation{n:nat}(b: !BufN(n), d: !OtDeviceRead): int = ot_device_pixels_at(b, d, 16)
