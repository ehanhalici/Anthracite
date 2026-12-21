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

(* The hops left are remaining + 1: the walk takes at most meta.used + 1 of them, so it starts at
   meta.used and ends below zero. *)
fun chain{n:nat}{r:int | r >= ~1} .<r+1>. (
    remaining: int(r),
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphLinkId,
    cursor: GlyphLinkId
):<1> GlyphAttachmentCheck =
    if ieq(cursor, ~1) then
        AttachmentValid()
    else if ieq(node, cursor) then
        AttachmentCycle()
    else if remaining < 0 then
        AttachmentInvalid()
    else
        case+ glyph_run_live(s, meta, cursor) of
        | @{found = false, at = _} => AttachmentInvalid()
        | @{found = true, at = at} => let
                val p = glyph_storage_position(s, at)
            in
                chain(remaining - 1, s, meta, node, p.parent)
            end

fn walked{n:nat}(
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    node: GlyphLinkId,
    parent: GlyphLinkId
):<1> GlyphAttachmentCheck = let
    val hops: Nat = meta.used
in
    chain(hops, s, meta, node, parent)
end

implement glyph_run_attachment_check(s, meta, node, p) =
    case+ p.attachment of
    | AttachmentNone() =>
        if ieq(p.parent, ~1) then
            AttachmentValid()
        else
            AttachmentInvalid()
    | AttachmentMark() =>
        if ilt(p.parent, 0) then
            AttachmentInvalid()
        else
            walked(s, meta, node, p.parent)
    | AttachmentCursive() =>
        if ilt(p.parent, 0) then
            AttachmentInvalid()
        else
            walked(s, meta, node, p.parent)
