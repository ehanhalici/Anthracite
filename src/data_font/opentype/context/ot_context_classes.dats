#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/context/ot_context_header.sats"
#include "foundation/arith_strict.hats"

fun read_class{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(n),
    field: int
): OtClassRead = let
    val w = ot_u16_row(b, sp, field)
    val child = ot_child_dyn{n,o,l}(sp, w.value, info.floor)
in
    if not(w.ok) then
        ClassRejected(ot_error(OtBounds(), sp))
    else
        case+ child.kind of
        | ChildMissing() => ClassRejected(ot_error(OtBounds(), sp))
        | ChildInvalid() => ClassRejected(ot_error(OtBounds(), sp))
        | ChildPresent() => ot_classdef_parse_n(b, child.span, info.glyphs)
end

(* Each class definition is bound to the image once, as it is read. *)
fun with_input{n:nat}(info: &OtContextInfoOf(n), c: &OtClassDefBoundOf(n)): OtContextInfoOf(n) =
    @{
        image = info.image,
        span = info.span,
        mode = info.mode,
        encoding = info.encoding,
        setHeader = info.setHeader,
        setCount = info.setCount,
        floor = info.floor,
        glyphs = info.glyphs,
        lookups = info.lookups,
        backClass = info.backClass,
        inputClass = c,
        lookClass = info.lookClass,
        pattern = info.pattern
    }

fun with_back{n:nat}(info: &OtContextInfoOf(n), c: &OtClassDefBoundOf(n)): OtContextInfoOf(n) =
    @{
        image = info.image,
        span = info.span,
        mode = info.mode,
        encoding = info.encoding,
        setHeader = info.setHeader,
        setCount = info.setCount,
        floor = info.floor,
        glyphs = info.glyphs,
        lookups = info.lookups,
        backClass = c,
        inputClass = info.inputClass,
        lookClass = info.lookClass,
        pattern = info.pattern
    }

fun with_look{n:nat}(info: &OtContextInfoOf(n), c: &OtClassDefBoundOf(n)): OtContextInfoOf(n) =
    @{
        image = info.image,
        span = info.span,
        mode = info.mode,
        encoding = info.encoding,
        setHeader = info.setHeader,
        setCount = info.setCount,
        floor = info.floor,
        glyphs = info.glyphs,
        lookups = info.lookups,
        backClass = info.backClass,
        inputClass = info.inputClass,
        lookClass = c,
        pattern = info.pattern
    }

fun bound_class{n:nat}(b: !BufN(n), c: OtClassInfo): Option_vt(OtClassDefBoundOf(n)) =
    ot_classdef_bind(bufn_capacity(b), c)

fun look{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(n)
): OtContextHeaderRead(n) =
    case+ read_class(b, sp, info, 8) of
    | ~ClassRejected(e) => ContextHeaderRejected(e)
    | ~ClassAccepted(c) => (
            case+ bound_class(b, c) of
            | ~None_vt() => ContextHeaderRejected(ot_error(OtBounds(), sp))
            | ~Some_vt(cb) => let
                    var c2: OtClassDefBoundOf(n) = cb
                in
                    ContextHeaderAccepted(with_look(info, c2))
                end
        )

fun back{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    sp: OtSpanAt(o, l),
    info: &OtContextInfoOf(n)
): OtContextHeaderRead(n) =
    case+ read_class(b, sp, info, 4) of
    | ~ClassRejected(e) => ContextHeaderRejected(e)
    | ~ClassAccepted(c) => (
            case+ bound_class(b, c) of
            | ~None_vt() => ContextHeaderRejected(ot_error(OtBounds(), sp))
            | ~Some_vt(cb) => let
                    var c2: OtClassDefBoundOf(n) = cb
                    var nb: OtContextInfoOf(n) = with_back(info, c2)
                in
                    look(b, sp, nb)
                end
        )

fun input_field(mode: OtContextMode): int =
    case+ mode of
    | ContextPlain() => 4
    | ContextChained() => 6

implement ot_context_classes{n,o,l}(b, sp, info) =
    case+ read_class(b, sp, info, input_field(info.mode)) of
    | ~ClassRejected(e) => ContextHeaderRejected(e)
    | ~ClassAccepted(c) => (
            case+ bound_class(b, c) of
            | ~None_vt() => ContextHeaderRejected(ot_error(OtBounds(), sp))
            | ~Some_vt(cb) => let
                    var c2: OtClassDefBoundOf(n) = cb
                    var out: OtContextInfoOf(n) = with_input(info, c2)
                in
                    case+ info.mode of
                    | ContextPlain() => ContextHeaderAccepted(out)
                    | ContextChained() => back(b, sp, out)
                end
        )
