#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/context/ot_context_header.sats"

fun accepted{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    p: OtContextPattern,
    glyphs: int,
    lookups: int,
    mode: OtContextMode
): OtContextHeaderRead(n) = let
    val floor = iadd(p.actionsAt, imul(p.actionCount, 4))
    val info = ot_context_info(
        bufn_capacity(b),
        s,
        mode,
        ContextCoverages(),
        0,
        0,
        floor,
        glyphs,
        lookups,
        p
    )
in
    ContextHeaderAccepted(info)
end

fun plain{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    lookups: int
): OtContextHeaderRead(n) =
    if s.length < 6 then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else let
        val input = ot_u16n(b, s, 2)
        and count = ot_u16n(b, s, 4)
        val at = iadd(6, imul(input, 2))
    in
        if ieq(input, 0) then
            ContextHeaderRejected(ot_error(OtFormat(), s))
        else if not(ot_rows_fit(s, 6, input, 2)) orelse not(ot_rows_fit(s, at, count, 4)) then
            ContextHeaderRejected(ot_error(OtBounds(), s))
        else
            accepted(
                b,
                s,
                @{
                    span = s,
                    backAt = 0,
                    backCount = 0,
                    inputAt = 6,
                    inputCount = input,
                    lookAt = 0,
                    lookCount = 0,
                    actionsAt = at,
                    actionCount = count
                },
                glyphs,
                lookups,
                ContextPlain()
            )
    end

fun actions{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    p: OtContextPattern,
    glyphs: int,
    lookups: int
): OtContextHeaderRead(n) =
    if not(ot_rows_fit(s, p.actionsAt, p.actionCount, 4)) then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else
        accepted(b, s, p, glyphs, lookups, ContextChained())

fun look{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    back: natLte(65535),
    inputAt: int,
    inputCount: natLte(65535),
    glyphs: int,
    lookups: int
): OtContextHeaderRead(n) = let
    val lookAt = iadd(iadd(inputAt, imul(inputCount, 2)), 2)
    val lw = ot_u16_row(b, s, isub(lookAt, 2))
    val lookCount = lw.value
    val actionsAt = iadd(iadd(lookAt, imul(lookCount, 2)), 2)
    val aw = ot_u16_row(b, s, isub(actionsAt, 2))
in
    if not(lw.ok) then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else if not(ot_rows_fit(s, iadd(lookAt, 2), lookCount, 2)) then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else if not(aw.ok) then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else
        actions(
            b,
            s,
            @{
                span = s,
                backAt = 4,
                backCount = back,
                inputAt = inputAt,
                inputCount = inputCount,
                lookAt = lookAt,
                lookCount = lookCount,
                actionsAt = actionsAt,
                actionCount = aw.value
            },
            glyphs,
            lookups
        )
end

fun input{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    back: natLte(65535),
    glyphs: int,
    lookups: int
): OtContextHeaderRead(n) = let
    val at = iadd(6, imul(back, 2))
    val cw = ot_u16_row(b, s, isub(at, 2))
    val count = cw.value
in
    if not(cw.ok) then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else if ieq(count, 0) then
        ContextHeaderRejected(ot_error(OtFormat(), s))
    else if not(ot_rows_fit(s, iadd(at, 2), count, 2)) then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else
        look(b, s, back, at, count, glyphs, lookups)
end

fun chained{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    lookups: int
): OtContextHeaderRead(n) =
    if s.length < 4 then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16n(b, s, 2)
    in
        if not(ot_rows_fit(s, 6, count, 2)) then
            ContextHeaderRejected(ot_error(OtBounds(), s))
        else
            input(b, s, count, glyphs, lookups)
    end

implement ot_context_direct{n,o,l}(b, s, glyphs, lookups, mode) =
    case+ mode of
    | ContextPlain() => plain(b, s, glyphs, lookups)
    | ContextChained() => chained(b, s, glyphs, lookups)
