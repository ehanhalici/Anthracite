#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

fn bindable(core: GlyphCore):<> bool =
    case+ core.association of
    | Unassociated() => true
    | LigatureMark() => true
    | LigatureOwner() => false
    | LigatureForward() => false

fn bind{n:nat}(
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    owner: GlyphNode(n),
    component: I32
):<!wrt> bool = let
    val core = glyph_storage_core(s, node)
    and target = glyph_storage_core(s, owner)
in
    if not(bindable(core)) then
        false
    else
        case+ target.association of
        | Unassociated() => false
        | LigatureMark() => false
        | LigatureForward() => false
        | LigatureOwner() =>
            if component < 0 then
                false
            else if component >= target.components then
                false
            else let
                val updated: GlyphCore = @{
                    glyph = core.glyph,
                    scalar = core.scalar,
                    sourceStart = core.sourceStart,
                    sourceEnd = core.sourceEnd,
                    cluster = core.cluster,
                    mask = core.mask,
                    association = LigatureMark(),
                    ligature = owner,
                    component = component,
                    components = 1,
                    multiplied = core.multiplied,
                    unicodeKind = core.unicodeKind,
                    ignorable = core.ignorable
                }
                val () = glyph_storage_set_core(s, node, updated)
            in
                true
            end
end

implement glyph_run_bind_mark(run, node, owner, component) = let
    val+ @GlyphRun(phase, meta, s) = run
in
    if ieq(node, owner) then let
        prval () = fold@(run)
    in
        GlyphRunEdited(run, GlyphNode())
    end else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => let
                prval () = fold@(run)
            in
                GlyphRunEdited(run, GlyphNode())
            end
        | @{found = true, at = a} =>
            case+ glyph_run_live(s, meta, owner) of
            | @{found = false, at = _} => let
                    prval () = fold@(run)
                in
                    GlyphRunEdited(run, GlyphNode())
                end
            | @{found = true, at = b} =>
                if bind(s, a, b, component) then let
                    prval () = fold@(run)
                in
                    GlyphRunEdited(run, GlyphUpdated())
                end else let
                    prval () = fold@(run)
                in
                    GlyphRunEdited(run, GlyphAssociationError())
                end
end
