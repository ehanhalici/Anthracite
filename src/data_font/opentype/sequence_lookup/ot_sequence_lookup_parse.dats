#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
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

fun cache{nb:nat}{kind:int}{g:nat | g <= 65535}(
    b: !BufN(nb),
    h: OtLookupInfo(1),
    glyphs: int(g),
    d: GsubSequenceDomain(kind)
): OtSequenceLookupBoundRead(kind, nb) =
    case+ ot_sequence_tables_read(b, h, glyphs, d) of
    | ~SequenceTablesRejected(e) => SequenceLookupBoundRejected(e)
    | ~SequenceTablesAccepted(t) => SequenceLookupBoundAccepted(OtSequenceLookupAt(h, glyphs, t))

fun checked{nb:nat}{kind:int}{g:nat | g <= 65535}(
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
    case+ ot_lookup_header_parse(b, s, OtSubstitution()) of
    | ~LookupHeaderRejected(e) => SequenceLookupBoundRejected(e)
    | ~LookupHeaderAccepted(h) => checked(b, h, glyphs, d)

(* The glyph domain, a uint16 above zero, as a static fact of the count. *)
fun domain{kind:int}{nb:nat}{g:nat}(
    b: !BufN(nb),
    s: OtSpan,
    g: int(g),
    d: GsubSequenceDomain(kind)
): OtSequenceLookupBoundRead(kind, nb) =
    if g > 0 then
        if g <= 65535 then
            ot_sequence_lookup_parse_bound(b, s, g, d)
        else
            SequenceLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    else
        SequenceLookupBoundRejected(ot_error(OtGlyphDomain(), s))

(* The one lift of the plain glyph count of the faces below; the missing fact is a caller (the
   substitution graph) that keeps the count as a natural number. A negative count is a glyph-domain
   rejection. *)
fun lifted{kind:int}{nb:nat}(
    b: !BufN(nb),
    s: OtSpan,
    glyphs: int,
    d: GsubSequenceDomain(kind)
): OtSequenceLookupBoundRead(kind, nb) =
    case+ nat_ix(glyphs) of
    | ~None_vt() => SequenceLookupBoundRejected(ot_error(OtGlyphDomain(), s))
    | ~Some_vt(g) => domain(b, s, g, d)

implement ot_sequence_lookup_parse(b, s, glyphs, d) =
    case+ lifted(b, s, glyphs, d) of
    | ~SequenceLookupBoundRejected(e) => SequenceLookupRejected(e)
    | ~SequenceLookupBoundAccepted(lookup) =>
        SequenceLookupAccepted(OtSequenceLookup(bufn_capacity(b), lookup))

(* The deleting lookup's header with no subtables and an empty table array: no glyph matches it,
   so it never reaches the run engine. It keeps the image length of the lookup it replaces. *)
fun inert{m:nat}(image: int(m), lookup: OtSequenceLookupOf(0, m)): OtSequenceLookup(2) = let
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
    OtSequenceLookup(image, OtSequenceLookupAt(bare, glyphs, ot_sequence_tables_make{m}(image, 0)))
end

(* The Multiple read was rejected with e: the lookup is kept inert only when it reads cleanly with
   empty sequences allowed; otherwise e stands. *)
fun deleting{nb:nat}(b: !BufN(nb), s: OtSpan, glyphs: int, e: OtError): OtSequenceLookupRead(2) =
    case+ ot_sequence_lookup_parse(b, s, glyphs, GsubDeletion()) of
    | ~SequenceLookupRejected(other) => SequenceLookupRejected(e)
    | ~SequenceLookupAccepted(boxed) => let
            val+ ~OtSequenceLookup(image, lookup) = boxed
        in
            SequenceLookupAccepted(inert(image, lookup))
        end

implement ot_multiple_lookup_parse(b, s, glyphs) =
    case+ ot_sequence_lookup_parse(b, s, glyphs, GsubMultiple()) of
    | ~SequenceLookupRejected(e) => deleting(b, s, glyphs, e)
    | ~SequenceLookupAccepted(t) => SequenceLookupAccepted(t)
