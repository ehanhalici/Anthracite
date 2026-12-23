#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"

fn cache{nb:nat}{kind:int}{g:pos | g <= 65535}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g),
    d: GsubSequenceDomain(kind)
):<1> OtSequenceLookupBoundRead(kind, nb) =
    case+ ot_sequence_tables_read(b, h, glyphs, d) of
    | ~SequenceTablesRejected(e) => SequenceLookupBoundRejected(e)
    | ~SequenceTablesAccepted(t) => SequenceLookupBoundAccepted(OtSequenceLookupAt(h, glyphs, t))

fn checked{nb:nat}{kind:int}{g:pos | g <= 65535}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g),
    d: GsubSequenceDomain(kind)
):<1> OtSequenceLookupBoundRead(kind, nb) =
    if ot_sequence_action_matches(d, h.action) then
        cache(b, h, glyphs, d)
    else
        case+ h.action of
        | SubExtension() => (
                case+ ot_extension_lookup_validate(
                    b,
                    h.span,
                    OtSubstitution(),
                    h.count,
                    ot_lookup_header_floor(h)
                ) of
                | ~Some_vt(e) => SequenceLookupBoundRejected(e)
                | ~None_vt() => cache(b, h, glyphs, d)
            )
        | SubSingle() => SequenceLookupBoundRejected(ot_error(OtUnsupported(), h.span))
        | SubMultiple() => SequenceLookupBoundRejected(ot_error(OtUnsupported(), h.span))
        | SubAlternate() => SequenceLookupBoundRejected(ot_error(OtUnsupported(), h.span))
        | SubLigature() => SequenceLookupBoundRejected(ot_error(OtUnsupported(), h.span))
        | SubContext() => SequenceLookupBoundRejected(ot_error(OtUnsupported(), h.span))
        | SubChained() => SequenceLookupBoundRejected(ot_error(OtUnsupported(), h.span))
        | SubReverse() => SequenceLookupBoundRejected(ot_error(OtUnsupported(), h.span))

implement ot_sequence_lookup_parse_bound(b, s, glyphs, d) =
    case+ ot_lookup_header_parse(b, s, OtSubstitution()) of
    | ~LookupHeaderRejected(e) => SequenceLookupBoundRejected(e)
    | ~LookupHeaderAccepted(h) => checked(b, h, glyphs, d)

(* The deleting lookup's header with no subtables and an empty table array: no glyph matches it,
   so it never reaches the run engine. It keeps the image length of the lookup it replaces. *)
fn inert_at{m:nat}(
    image: int(m),
    lookup: OtSequenceLookupOf(0, m)
):<1> OtSequenceLookupOf(2, m) = let
    val+ ~OtSequenceLookupAt(h, glyphs, tables) = lookup
    val () = ot_sequence_tables_dispose(tables)
    val bare: OtLookupInfo(1) = @{
        span = h.span,
        action = h.action,
        flags = h.flags,
        count = 0,
        markSet = h.markSet
    }
in
    OtSequenceLookupAt(bare, glyphs, ot_sequence_tables_make{m}(image, 0))
end

fn deleting_bound{nb:nat}{g:pos | g <= 65535}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: int(g),
    e: OtError
):<1> OtSequenceLookupBoundRead(2, nb) =
    case+ ot_sequence_lookup_parse_bound(b, s, glyphs, GsubDeletion()) of
    | ~SequenceLookupBoundRejected(other) => SequenceLookupBoundRejected(e)
    | ~SequenceLookupBoundAccepted(lookup) =>
        SequenceLookupBoundAccepted(inert_at(bufn_capacity(b), lookup))

implement ot_multiple_lookup_parse_bound(b, s, glyphs) =
    case+ ot_sequence_lookup_parse_bound(b, s, glyphs, GsubMultiple()) of
    | ~SequenceLookupBoundRejected(e) => deleting_bound(b, s, glyphs, e)
    | ~SequenceLookupBoundAccepted(t) => SequenceLookupBoundAccepted(t)

implement ot_multiple_lookup_inert_of(h, lookup) = let
    val+ OtSequenceLookupAt(bare, glyphs, tables) = lookup
in
    h.count > 0 andalso bare.count = 0
end
