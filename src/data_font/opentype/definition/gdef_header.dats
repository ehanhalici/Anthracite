#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_header.sats"

fn version_of(code: natLte(65535)):<> Option_vt(GdefVersion) =
    case+ code of
    | 0 => Some_vt(Gdef10())
    | 2 => Some_vt(Gdef12())
    | 3 => Some_vt(Gdef13())
    | _ => None_vt()

(* Two children as one: invalid when either is. *)
fn both(a: OtChildKind, b: OtChildKind):<> OtChildKind =
    case+ a of
    | ChildInvalid() => a
    | ChildMissing() => b
    | ChildPresent() => b

fn offsets_kind{n:nat}(h: GdefHeaderInfoOf(n)):<> OtChildKind =
    both(
        h.classes.kind,
        both(
            h.attach.kind,
            both(h.carets.kind, both(h.markAttach.kind, both(h.markSets.kind, h.variations.kind)))
        )
    )

(* The span holds the version's header (floor = 12, 14 or 18 bytes): every offset is a proven
   read; a version without mark sets / variations has offset 0 (missing). *)
fn header{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 12 <= l}{f,ms,vs:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    v: GdefVersion,
    floor: int(f),
    marks: int(ms),
    variations: int(vs)
):<1> GdefHeaderReadOf(n) = let
    val h: GdefHeaderInfoOf(n) = @{
        span = s,
        version = v,
        classes = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 4), floor),
        attach = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 6), floor),
        carets = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 8), floor),
        markAttach = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 10), floor),
        markSets = ot_child_at{n,o,l}(s, marks, floor),
        variations = ot_child_at{n,o,l}(s, variations, floor)
    }
in
    case+ offsets_kind{n}(h) of
    | ChildMissing() => GdefHeaderAcceptedOf(h)
    | ChildPresent() => GdefHeaderAcceptedOf(h)
    | ChildInvalid() => GdefHeaderRejectedOf(ot_error(OtBounds(), s))
end

fn parse_version{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 12 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    v: GdefVersion
):<1> GdefHeaderReadOf(n) =
    case+ v of
    | Gdef10() => header(b, s, v, 12, 0, 0)
    | Gdef12() =>
        if s.length < 14 then
            GdefHeaderRejectedOf(ot_error(OtBounds(), s))
        else
            header(b, s, v, 14, ot_u16_at(b, s, 12), 0)
    | Gdef13() =>
        if s.length < 18 then
            GdefHeaderRejectedOf(ot_error(OtBounds(), s))
        else
            header(b, s, v, 18, ot_u16_at(b, s, 12), ot_u32_at(b, s, 14))

implement gdef_header_parse_n(b, s) = let
    val cap = bufn_capacity(b)
in
    if s.length < 12 then
        GdefHeaderRejectedOf(ot_error(OtBounds(), s))
    else if ot_u16_at(b, s, 0) != 1 then
        GdefHeaderRejectedOf(ot_error(OtFormat(), s))
    else
        case+ version_of(ot_u16_at(b, s, 2)) of
        | ~None_vt() => GdefHeaderRejectedOf(ot_error(OtFormat(), s))
        | ~Some_vt(v) => parse_version(b, s, v)
end

implement gdef_header_info_of(h) =
    @{
        span = h.span,
        version = h.version,
        classes = h.classes,
        attach = h.attach,
        carets = h.carets,
        markAttach = h.markAttach,
        markSets = h.markSets,
        variations = h.variations
    }

fn parse_bound{n:nat}(b: !BufN(n), s0: OtSpan):<1> GdefHeaderRead = let
    val s = ot_span_lift(s0)
in
    if not(ot_span_in(bufn_len(b), s)) then
        GdefHeaderRejected(ot_error(OtBounds(), s0))
    else
        case+ gdef_header_parse_n(b, s) of
        | ~GdefHeaderAcceptedOf(h) => GdefHeaderAccepted(gdef_header_info_of{n}(h))
        | ~GdefHeaderRejectedOf(e) => GdefHeaderRejected(e)
end

implement gdef_header_parse(b, s) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s)
    val () = buf_unindex_borrow(b)
in
    r
end

fn bind{n:nat}{m:nat | m <= n}(m: int(m), h: GdefHeaderInfo):<> Option_vt(GdefHeaderInfoOf(n)) =
    case+ ot_child_bind{n}{m}(m, h.classes) of
    | ~None_vt() => None_vt()
    | ~Some_vt(classes) =>
        case+ ot_child_bind{n}{m}(m, h.attach) of
        | ~None_vt() => None_vt()
        | ~Some_vt(attach) =>
            case+ ot_child_bind{n}{m}(m, h.carets) of
            | ~None_vt() => None_vt()
            | ~Some_vt(carets) =>
                case+ ot_child_bind{n}{m}(m, h.markAttach) of
                | ~None_vt() => None_vt()
                | ~Some_vt(markAttach) =>
                    case+ ot_child_bind{n}{m}(m, h.markSets) of
                    | ~None_vt() => None_vt()
                    | ~Some_vt(markSets) =>
                        case+ ot_child_bind{n}{m}(m, h.variations) of
                        | ~None_vt() => None_vt()
                        | ~Some_vt(variations) => Some_vt(@{
                                span = h.span,
                                version = h.version,
                                classes = classes,
                                attach = attach,
                                carets = carets,
                                markAttach = markAttach,
                                markSets = markSets,
                                variations = variations
                            })

implement gdef_header_bind{n}(b, h) = bind{n}(bufn_len(b), h)
