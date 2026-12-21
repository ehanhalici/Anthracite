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
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_params_kind.sats"
staload "data_font/opentype/features/ot_feature_params.sats"

fn accept(p: OtFeatureParams):<> OtFeatureParamsRead = FeatureParamsAccepted(p)

implement ot_feature_params_dispose(p) =
    case+ p of
    | ~ParamsSize(value) => ()
    | ~ParamsStylistic(value) => ()
    | ~ParamsVariant(value) => ()
    | ~ParamsOpaque() => ()
    | ~ParamsAbsent() => ()

fn reject(reason: OtErrorReason, s: OtSpan):<> OtFeatureParamsRead =
    FeatureParamsRejected(ot_error(reason, s))

(* 'size': a nonzero subfamily identifier requires a name ID in 256..32767. *)
fn size_name_valid(name: natLte(65535)):<1> bool = ige(name, 256) andalso ile(name, 32767)

fn size_read{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 10 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtFeatureParamsRead = let
    val design = ot_u16_at(b, s, 0)
    val subfamily = ot_u16_at(b, s, 2)
    val name = ot_u16_at(b, s, 4)
    val rangeStart = ot_u16_at(b, s, 6)
    val rangeEnd = ot_u16_at(b, s, 8)
in
    if ieq(design, 0) orelse (ine(subfamily, 0) andalso not(size_name_valid(name))) then
        reject(OtFormat(), s)
    else if igt(rangeStart, rangeEnd) then
        reject(OtOrder(), s)
    else
        accept(ParamsSize(@{
            design = design,
            subfamily = subfamily,
            name = name,
            rangeStart = rangeStart,
            rangeEnd = rangeEnd
        }))
end

fn size{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtFeatureParamsRead =
    if s.length < 10 then
        reject(OtBounds(), s)
    else
        size_read(b, s)

(* ss01-ss20: the leading version is a minor version; later minor versions
   only append data, so the two defined fields are read for any value. *)
fn stylistic{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtFeatureParamsRead =
    if s.length < 4 then
        reject(OtBounds(), s)
    else
        accept(ParamsStylistic(@{version = ot_u16_at(b, s, 0), name = ot_u16_at(b, s, 2)}))

(* uint24 scalar at relative offset: u16(off)*256 + low byte of u16(off+1), both reads
   proven inside the span (off + 3 <= length). *)
fn scalar_at{n,o,l,r:nat | o + l <= n; o + l <= SZ_MAX; r + 3 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    off: int(r)
):<1> natLte(16777215) = ot_u16_at(b, s, off) * 256 + ot_u16_at(b, s, off + 1) % 256

fn scalar_valid(cp: natLte(16777215)):<1> bool =
    ile(cp, UNICODE_MAX_SCALAR) andalso not(ige(cp, UNICODE_SURROGATE_START) andalso ile(cp, 57343))

fun chars_valid{n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 14 + 3 * c <= l; i <= c} .<c-i>. (
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    i: int(i)
):<1> bool =
    if i >= count then
        true
    else if not(scalar_valid(scalar_at(b, s, 14 + 3 * i))) then
        false
    else
        chars_valid(b, s, count, i + 1)

(* cv01-cv99: format 0 header of 14 bytes, then charCount uint24 scalars.
   Without named parameters the first-parameter name ID must be zero. *)
fn variant_read{n,o,l:nat | o + l <= n; o + l <= SZ_MAX; 14 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtFeatureParamsRead = let
    val format = ot_u16_at(b, s, 0)
    val count = ot_u16_at(b, s, 12)
    val named = ot_u16_at(b, s, 8)
    val first = ot_u16_at(b, s, 10)
in
    if ine(format, 0) then
        reject(OtFormat(), s)
    else if s.length < 14 + 3 * count then
        reject(OtBounds(), s)
    else if ieq(named, 0) andalso ine(first, 0) then
        reject(OtFormat(), s)
    else if not(chars_valid(b, s, count, 0)) then
        reject(OtFormat(), s)
    else
        accept(ParamsVariant(@{
            label = ot_u16_at(b, s, 2),
            tooltip = ot_u16_at(b, s, 4),
            sample = ot_u16_at(b, s, 6),
            named = named,
            first = first,
            charCount = count
        }))
end

fn variant{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l)
):<1> OtFeatureParamsRead =
    if s.length < 14 then
        reject(OtBounds(), s)
    else
        variant_read(b, s)

fn present{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    tag: OtTag,
    s: OtSpanAt(o, l)
):<1> OtFeatureParamsRead =
    case+ ot_params_kind_of(tag) of
    | ParamsKindSize() => size(b, s)
    | ParamsKindStylistic() => stylistic(b, s)
    | ParamsKindVariant() => variant(b, s)
    | ParamsKindOpaque() => accept(ParamsOpaque())

fn parsed{n:nat | n <= SZ_MAX}(
    b: !BufN(n),
    tag: OtTag,
    params: OtChildOf(n)
):<1> OtFeatureParamsRead =
    case+ params.kind of
    | ChildMissing() => accept(ParamsAbsent())
    | ChildInvalid() => reject(OtBounds(), params.span)
    | ChildPresent() => present(b, tag, params.span)

(* The capacity of an image is at most SZ_MAX: the offset sums below add without a check. *)
implement ot_feature_params_parse_n(b, tag, params) = let
    val cap = bufn_capacity(b)
in
    parsed(b, tag, params)
end

fn parse_bound{n:nat | n <= SZ_MAX}(
    b: !BufN(n),
    tag: OtTag,
    params: OtChild
):<1> OtFeatureParamsRead =
    case+ params.kind of
    | ChildMissing() => accept(ParamsAbsent())
    | ChildInvalid() => reject(OtBounds(), params.span)
    | ChildPresent() => let
            val s = ot_span_lift(params.span)
        in
            if ot_span_in(bufn_len(b), s) then
                present(b, tag, s)
            else
                reject(OtBounds(), params.span)
        end

implement ot_feature_params_parse(b, tag, params) = let
    val () = buf_index_borrow(b)
    val r = parse_bound(b, tag, params)
    val () = buf_unindex_borrow(b)
in
    r
end
