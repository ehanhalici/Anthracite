#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
staload "data_font/opentype/substitution/gsub_sequence_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_types.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup_work.sats"
staload "data_font/opentype/sequence_lookup/ot_sequence_lookup.sats"

fun cache{nb:nat}{kind:int}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g),
    d: GsubSequenceDomain(kind)
): OtSequenceLookupBoundRead(kind, nb) =
    case+ ot_sequence_tables_read(b, h, glyphs, d) of
    | ~SequenceTablesRejected(e) => SequenceLookupBoundRejected(e)
    | ~SequenceTablesAccepted(t) => SequenceLookupBoundAccepted(OtSequenceLookupAt(h, glyphs, t))

fun checked{nb:nat}{kind:int}{g:nat}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g),
    d: GsubSequenceDomain(kind)
): OtSequenceLookupBoundRead(kind, nb) =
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
    if not(ot_glyph_domain_valid(glyphs)) then
        SequenceLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        case+ nat_ix(glyphs) of
        | ~None_vt() => let
                val () =
                    println!("event=sequence_lookup_parse status=rejected reason=negative_glyphs")
            in
                SequenceLookupBoundRejected(ot_error(OtGlyphDomain(), s))
            end
        | ~Some_vt(g) =>
            case+ ot_lookup_header_parse(b, s, OtSubstitution()) of
            | ~LookupHeaderRejected(e) => SequenceLookupBoundRejected(e)
            | ~LookupHeaderAccepted(h) => checked(b, h, g, d)

implement ot_sequence_lookup_parse(b, s, glyphs, d) =
    case+ ot_sequence_lookup_parse_bound(b, s, glyphs, d) of
    | ~SequenceLookupBoundRejected(e) => SequenceLookupRejected(e)
    | ~SequenceLookupBoundAccepted(lookup) =>
        SequenceLookupAccepted(OtSequenceLookup(bufn_capacity(b), lookup))

(* The deleting lookup's header with no subtables and an empty table array: no glyph matches it,
   so it never reaches the run engine. *)
fun inert{nb:nat}(image: int(nb), lookup: OtSequenceLookupOf(0, nb)): OtSequenceLookup(2) = let
    val+ ~OtSequenceLookupAt(h, glyphs, tables) = lookup
    val () = ot_sequence_tables_dispose(tables)
    val bare: OtLookupInfo(1) = @{
        span = h.span,
        action = h.action,
        flags = h.flags,
        count = 0,
        markSet = h.markSet
    }
    val () = println!(
        "event=gsub_multiple status=inert reason=deleting_sequence fallback=lookup_without_subtables"
    )
in
    OtSequenceLookup(image, OtSequenceLookupAt(bare, glyphs, ot_sequence_tables_make{nb}(image, 0)))
end

(* The Multiple read was rejected with e: the lookup is kept inert only when it reads cleanly with
   empty sequences allowed; otherwise e stands. *)
fun deleting{nb:nat}(b: !BufN(nb), s: OtSpan, glyphs: int, e: OtError): OtSequenceLookupRead(2) =
    case+ ot_sequence_lookup_parse_bound(b, s, glyphs, GsubDeletion()) of
    | ~SequenceLookupBoundRejected(other) => SequenceLookupRejected(e)
    | ~SequenceLookupBoundAccepted(lookup) =>
        SequenceLookupAccepted(inert(bufn_capacity(b), lookup))

implement ot_multiple_lookup_parse(b, s, glyphs) =
    case+ ot_sequence_lookup_parse(b, s, glyphs, GsubMultiple()) of
    | ~SequenceLookupRejected(e) => deleting(b, s, glyphs, e)
    | ~SequenceLookupAccepted(t) => SequenceLookupAccepted(t)
