#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_header.sats"
staload "data_font/opentype/layout/ot_layout_records.sats"

(* The header was proven at least floor >= 10 bytes long, so the three offsets are proven reads;
   each list needs its two-byte count inside its own span. *)
fn missing_child{n:nat}():<> OtChildOf(n) =
    @{kind = ChildMissing(), span = @{offset = 0, length = 0}}

fn rejected{n:nat}{o,l:nat}(s: OtSpanAt(o, l)):<> OtLayoutHeaderReadOf(n) =
    HeaderRejectedOf(ot_error(OtBounds(), s))

(* The three lists of a present header, each a present child with its two-byte count inside its
   own span. *)
fn lists{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 10 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    scripts: OtChildSzOf(n),
    features: OtChildSzOf(n),
    lookups: OtChildSzOf(n),
    variations: OtChildOf(n)
):<1> OtLayoutHeaderReadOf(n) = let
    val ss = scripts.span
    and fs = features.span
    and ls = lookups.span
in
    if ss.length < 2 then
        rejected(s)
    else if fs.length < 2 then
        rejected(s)
    else if ls.length < 2 then
        rejected(s)
    else let
        val sr: OtRecordHeadOf(n) = ot_record_head_n(b, ss, 2)
        val fr: OtRecordHeadOf(n) = ot_record_head_n(b, fs, 2)
        val count = ot_u16_at(b, ls, 0)
        val info: OtLayoutInfoOf(n) = @{
            span = s,
            scripts = sr,
            features = fr,
            lookups = ls,
            lookupCount = count,
            variations = variations
        }
    in
        HeaderAcceptedOf(info)
    end
end

fn offsets{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 10 <= l}{f:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    floor: int(f),
    variations: OtChildOf(n)
):<1> OtLayoutHeaderReadOf(n) = let
    val scripts = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 4), floor)
    val features = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 6), floor)
    val lookups = ot_child_at{n,o,l}(s, ot_u16_at(b, s, 8), floor)
in
    case+ scripts.kind of
    | ChildMissing() => rejected(s)
    | ChildInvalid() => rejected(s)
    | ChildPresent() =>
        case+ features.kind of
        | ChildMissing() => rejected(s)
        | ChildInvalid() => rejected(s)
        | ChildPresent() =>
            case+ lookups.kind of
            | ChildMissing() => rejected(s)
            | ChildInvalid() => rejected(s)
            | ChildPresent() => lists(b, s, scripts, features, lookups, variations)
end

fn version_one{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 10 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtLayoutHeaderReadOf(n) =
    if s.length < 14 then
        HeaderRejectedOf(ot_error(OtBounds(), s))
    else let
        val vchild = ot_child_at{n,o,l}(s, ot_u32_at(b, s, 10), 14)
    in
        case+ vchild.kind of
        | ChildInvalid() => HeaderRejectedOf(ot_error(OtBounds(), s))
        | ChildMissing() => offsets(b, s, 14, vchild)
        | ChildPresent() => offsets(b, s, 14, vchild)
    end

implement ot_layout_header_parse_n{n,o,l}(b, s) = let
    val cap = bufn_capacity(b)
in
    if s.length < 10 then
        HeaderRejectedOf(ot_error(OtBounds(), s))
    else if ot_u16_at(b, s, 0) != 1 then
        HeaderRejectedOf(ot_error(OtFormat(), s))
    else
        case+ ot_u16_at(b, s, 2) of
        | 0 => offsets(b, s, 10, missing_child{n}())
        | 1 => version_one(b, s)
        | _ => HeaderRejectedOf(ot_error(OtFormat(), s))
end

implement ot_layout_info_of(info) =
    @{
        span = info.span,
        scripts = info.scripts,
        features = info.features,
        lookups = info.lookups,
        lookupCount = info.lookupCount,
        variations = info.variations
    }

fn parse_bound{n:nat}(b: !BufN(n), s0: OtSpan):<1> OtLayoutHeaderRead = let
    val s = ot_span_lift(s0)
in
    if not(ot_span_in(bufn_len(b), s)) then
        HeaderRejected(ot_error(OtBounds(), s0))
    else
        case+ ot_layout_header_parse_n(b, s) of
        | ~HeaderAcceptedOf(info) => HeaderAccepted(ot_layout_info_of{n}(info))
        | ~HeaderRejectedOf(e) => HeaderRejected(e)
end

implement ot_layout_header_parse(b, s) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, s)
    val () = buf_unindex_borrow(b)
in
    r
end

(* ---- binding a stored descriptor (public faces) ---- *)
fn records_bind{n:nat}{m:nat | m <= n}(
    m: int(m),
    r: OtRecordList
):<> Option_vt(OtRecordHeadOf(n)) = let
    val s = ot_span_lift(r.span)
    val h = r.header
    val c = r.count
in
    if not(ot_span_in(m, s)) then
        None_vt()
    else if h > s.length then
        None_vt()
    else
        Some_vt(@{span = s, header = h, count = c})
end

fn info_bind{n:nat}{m:nat | m <= n}(
    m: int(m),
    info: &OtLayoutInfo
):<> Option_vt(OtLayoutInfoOf(n)) = let
    val s = ot_span_lift(info.span)
    val ls = ot_span_lift(info.lookups)
    val lc = info.lookupCount
in
    if not(ot_span_in(m, s)) then
        None_vt()
    else if not(ot_span_in(m, ls)) then
        None_vt()
    else
        case+ records_bind{n}{m}(m, info.scripts) of
        | ~None_vt() => None_vt()
        | ~Some_vt(sr) =>
            case+ records_bind{n}{m}(m, info.features) of
            | ~None_vt() => None_vt()
            | ~Some_vt(fr) =>
                case+ ot_child_bind{n}{m}(m, info.variations) of
                | ~None_vt() => None_vt()
                | ~Some_vt(v) => Some_vt(@{
                        span = s,
                        scripts = sr,
                        features = fr,
                        lookups = ls,
                        lookupCount = lc,
                        variations = v
                    })
end

implement ot_layout_info_bind{n}(b, info) = info_bind{n}(bufn_len(b), info)
