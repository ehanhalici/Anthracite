#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_header.sats"
#include "foundation/arith_strict.hats"

fn empty_class{m:nat}(image: int(m)):<> OtClassDefBoundOf(m) = ot_classdef_vacant(image)

implement ot_context_empty_pattern{m,o,l}(s) =
    @{
        span = s,
        backAt = 0,
        backCount = 0,
        inputAt = 0,
        inputCount = 0,
        lookAt = 0,
        lookCount = 0,
        actionsAt = 0,
        actionCount = 0
    }

implement ot_context_info{m,o,l}(
    image,
    s,
    mode,
    encoding,
    header,
    count,
    floor,
    glyphs,
    lookups,
    pattern
) =
    @{
        image = image,
        span = s,
        mode = mode,
        encoding = encoding,
        setHeader = header,
        setCount = count,
        floor = floor,
        glyphs = glyphs,
        lookups = lookups,
        backClass = empty_class(image),
        inputClass = empty_class(image),
        lookClass = empty_class(image),
        pattern = pattern
    }
