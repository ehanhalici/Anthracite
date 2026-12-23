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
#include "foundation/arith_strict.hats"

(* The pattern's action records are the last words the table needs: its floor is where they end. *)
fn accepted{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    p: OtContextPatternOf(n),
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    mode: OtContextMode
):<> OtContextHeaderRead(n) = let
    val floor = p.actionsAt + 4 * p.actionCount
    val info = ot_context_info(
        bufn_capacity(b),
        @{span = s, header = 0, count = 0},
        mode,
        ContextCoverages(),
        floor,
        glyphs,
        lookups,
        p
    )
in
    ContextHeaderAccepted(info)
end

fn plain{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: OtGlyphCount,
    lookups: natLte(65535)
):<1> OtContextHeaderRead(n) =
    if s.length < 6 then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else let
        val input = ot_u16_at(b, s, 2)
        and count = ot_u16_at(b, s, 4)
        val at = 6 + 2 * input
    in
        if input = 0 then
            ContextHeaderRejected(ot_error(OtFormat(), s))
        else if at > s.length then
            ContextHeaderRejected(ot_error(OtBounds(), s))
        else if at + 4 * count > s.length then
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

(* The action count word follows the look run: actionsAt = lookAt + 2 * lookCount + 2. *)
fun actions
    {n,o,l,bc,ia,ic,la,lc:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        4 + 2 * bc <= l;
        bc <= 65535;
        ic <= 65535;
        lc <= 65535;
        ia + 2 * ic <= l + 2;
        la <= 300000;
        la + 2 * lc <= l
    }
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    back: int(bc),
    inputAt: int(ia),
    inputCount: int(ic),
    lookAt: int(la),
    lookCount: int(lc),
    glyphs: OtGlyphCount,
    lookups: natLte(65535)
):<1> OtContextHeaderRead(n) = let
    val actionsAt = lookAt + 2 * lookCount + 2
in
    if actionsAt > s.length then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, actionsAt - 2)
    in
        if actionsAt + 4 * count > s.length then
            ContextHeaderRejected(ot_error(OtBounds(), s))
        else
            accepted(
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
                    actionCount = count
                },
                glyphs,
                lookups,
                ContextChained()
            )
    end
end

fun look
    {n,o,l,bc,ia,ic:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        4 + 2 * bc <= l;
        bc <= 65535;
        ic <= 65535;
        ia <= 140000;
        ia + 2 + 2 * ic <= l
    }
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    back: int(bc),
    inputAt: int(ia),
    inputCount: int(ic),
    glyphs: OtGlyphCount,
    lookups: natLte(65535)
):<1> OtContextHeaderRead(n) = let
    val lookAt = inputAt + 2 * inputCount + 2
    val lookCount = ot_u16_at(b, s, lookAt - 2)
in
    if lookAt + 2 * lookCount > s.length then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else
        actions(b, s, back, inputAt, inputCount, lookAt, lookCount, glyphs, lookups)
end

fn input{n,o,l,bc:nat | o + l <= n; o + l <= SZ_MAX; bc <= 65535; 6 + 2 * bc <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    back: int(bc),
    glyphs: OtGlyphCount,
    lookups: natLte(65535)
):<1> OtContextHeaderRead(n) = let
    val at = 6 + 2 * back
    val count = ot_u16_at(b, s, at - 2)
in
    if count = 0 then
        ContextHeaderRejected(ot_error(OtFormat(), s))
    else if at + 2 + 2 * count > s.length then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else
        look(b, s, back, at, count, glyphs, lookups)
end

fn chained{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: OtGlyphCount,
    lookups: natLte(65535)
):<1> OtContextHeaderRead(n) =
    if s.length < 4 then
        ContextHeaderRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, 2)
    in
        if 6 + 2 * count > s.length then
            ContextHeaderRejected(ot_error(OtBounds(), s))
        else
            input(b, s, count, glyphs, lookups)
    end

implement ot_context_direct{n,o,l}(b, s, glyphs, lookups, mode) =
    case+ mode of
    | ContextPlain() => plain(b, s, glyphs, lookups)
    | ContextChained() => chained(b, s, glyphs, lookups)
