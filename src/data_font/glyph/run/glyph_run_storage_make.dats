#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "mem_array.hats"
#include "foundation/arith_strict.hats"
#include "foundation/quotient.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"

implement glyph_core_empty() =
    @{
        glyph = 0,
        scalar = 0,
        sourceStart = 0,
        sourceEnd = 0,
        cluster = 0,
        mask = 0u,
        association = Unassociated(),
        ligature = 0,
        component = 0,
        components = 0,
        multiplied = false,
        unicodeKind = GlyphUnclassified(),
        ignorable = false
    }

implement glyph_links_empty() = @{life = GlyphVacant(), previous = ~1, next = ~1}

implement glyph_position_empty() =
    @{
        xAdvance = 0,
        yAdvance = 0,
        xOffset = 0,
        yOffset = 0,
        attachment = AttachmentNone(),
        parent = ~1,
        anchorX = 0,
        anchorY = 0
    }

(* clamp: a row has a size; a zero one holds no rows, as an exhausted limit does *)
fn rows_fit{n:nat}{r:int}(count: int(n), bytes: size_t(r)):<> [b:bool | ~b || n <= SZ_MAX] bool(b) =
    if bytes > 0 then let
        prval () = quotient_le{268435456,r}()
    in
        g1int2uint_int_size(count) <= i2sz(GLYPH_STORAGE_BYTES_LIMIT) / bytes
    end else
        false

implement glyph_storage_capacity(count) =
    rows_fit(count, sizeof<GlyphCore> +sizeof<GlyphLinks> +sizeof<GlyphPosition>)

implement glyph_storage_make{n}(count) = let
    val size = g1int2uint_int_size(count)
    val core = mem_array_make_elt<GlyphCore>(size, glyph_core_empty())
    val links = mem_array_make_elt<GlyphStoredLinks(n)>(size, glyph_links_empty{n}())
    val positions = mem_array_make_elt<GlyphPosition>(size, glyph_position_empty())
in
    GlyphStorage(count, core, links, positions)
end

implement glyph_storage_count(s) = let
    val+ GlyphStorage(count, core, links, positions) = s
in
    count
end

implement glyph_storage_dispose(s) = let
    val+ ~GlyphStorage(count, core, links, positions) = s
    val () = mem_array_free(core, i2sz(count))
    and () = mem_array_free(links, i2sz(count))
in
    mem_array_free(positions, i2sz(count))
end
