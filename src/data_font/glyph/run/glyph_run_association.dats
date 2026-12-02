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

fun missing(): GlyphAssociationView = @{found = false, owner = ~1, component = 0, components = 0}

fun found{n:nat}(core: &GlyphCore, node: GlyphNode(n), component: int): GlyphAssociationView =
    if ige(component, core.components) then
        missing()
    else
        @{found = true, owner = node, component = component, components = core.components}

(* The hops left are remaining + 1: the walk takes at most meta.used + 1 of them, so it starts at
   meta.used and ends below zero. *)
fun owner{n:nat}{r:int | r >= ~1} .<r+1>. (
    remaining: int(r),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: int,
    component: int
): GlyphAssociationView =
    if remaining < 0 then
        missing()
    else if ilt(node, 0) orelse ige(node, meta.used) then
        missing()
    else
        case+ glyph_storage_node(s, node) of
        | @{found = false, at = _} => missing()
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
            in
                case+ core.association of
                | Unassociated() => missing()
                | LigatureMark() => missing()
                | LigatureForward() =>
                    if igt(core.component, isub(GLYPH_COMPONENT_LIMIT, component)) then
                        missing()
                    else
                        owner(
                            remaining - 1,
                            s,
                            meta,
                            core.ligature,
                            iadd(component, core.component)
                        )
                | LigatureOwner() => (
                        case+ glyph_run_live(s, meta, node) of
                        | @{found = false, at = _} => missing()
                        | @{found = true, at = live} => found{n}(core, at, component)
                    )
            end

implement glyph_run_association(s, meta, node) =
    case+ glyph_run_live(s, meta, node) of
    | @{found = false, at = _} => missing()
    | @{found = true, at = at} => let
            var core: GlyphCore = glyph_storage_core(s, at)
        in
            case+ core.association of
            | Unassociated() => missing()
            | LigatureOwner() => missing()
            | LigatureForward() => missing()
            | LigatureMark() => let
                    val hops: Nat = meta.used
                in
                    owner(hops, s, meta, core.ligature, core.component)
                end
        end

implement glyph_run_mark_association(run, node) = let
    val+ GlyphRun(phase, meta, s) = run
    var mm: GlyphRunMeta = meta
in
    glyph_run_association(s, mm, node)
end
