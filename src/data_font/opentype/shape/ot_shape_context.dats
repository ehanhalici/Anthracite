#include "data_font/opentype/shape/ot_shape_internal.hats"
staload "os/cstr.sats"

(* Byte index i < c holds from the invariant i + left <= c. *)
fun copy{c,i,n:nat | i + n <= c} .<n>. (
    left: int(n),
    text: string,
    b: !BufN(c),
    index: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(b, index, c_str_byte(text, index))
    in
        copy(left - 1, text, b, index + 1)
    end

(* n bytes; one spare byte keeps an empty table allocated. *)
fun bytes_store{n:nat}(n: int(n)): [c:nat | n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(n)

fun feature_set_of{n:nat}(text: string, size: int(n)): OtFeatureSetRead = let
    val b = bytes_store(size)
    val () = copy(size, text, b, 0)
    val () = bufn_set_len(b, size)
in
    ot_feature_set_parse(buf_index_close(b))
end

fun feature_set(text: string): OtFeatureSetRead = let
    val size = airlock_int(c_strlen(text))
in
    if size >= 0 then
        feature_set_of(text, size)
    else let
        val () = println!("event=ot_shape_context status=rejected reason=negative_tag_list_size")
    in
        FeatureSetRejected(OtBounds())
    end
end

fun contains(tag: OtTag, text: string): bool =
    case+ feature_set(text) of
    | ~FeatureSetRejected(e) => false (* an unparsable tag list names no tag *)
    | ~FeatureSetAccepted(set) => let
            val result = ot_feature_set_contains(set, tag)
            val () = ot_feature_set_dispose(set)
        in
            result
        end

fun required_stage{kind:int}{n:nat} .<n>. (
    left: int(n),
    domain: OtLayoutDomain(kind),
    r: OtShapeRequest,
    tag: OtTag,
    index: int
): OtShapeStage =
    if left = 0 then
        ot_shape_stage_of(domain, r.profile, 0)
    else let
        val stage = ot_shape_stage_of(domain, r.profile, index)
    in
        if contains(tag, ot_shape_stage_tags(r, stage)) then
            stage
        else
            required_stage(left - 1, domain, r, tag, iadd(index, 1))
    end

fun language{nb:nat}(b: !BufN(nb), script: OtChild, request: OtShapeLanguage): OtChild =
    case+ request of
    | ShapeDefaultLanguage() => ot_language_default(b, script)

fun required{nb:nat}(b: !BufN(nb), l: OtChild): OtIndex =
    case+ l.kind of
    | ChildPresent() => let
            val info = ot_language_info_in(b, l.span)
        in
            info.required
        end
    | ChildMissing() => @{found = false, index = 0}
    | ChildInvalid() => @{found = false, index = 0}

implement ot_shape_context(b, t, domain, r, masks) = let
    var info: OtLayoutInfo = ot_layout_info(t)
    val script = ot_script_select(b, info, r.script)
    val language = language(b, script, r.language)
    val required = required(b, language)
    val stage =
        if required.found then
            required_stage(
                ot_shape_stage_count(domain, r.profile),
                domain,
                r,
                ot_record_tag(b, info.features, required.index),
                0
            )
        else
            ShapeVariation()
in
    @{
        domain = domain,
        request = r,
        masks = masks,
        language = language,
        required = required,
        requiredStage = stage
    }
end

fun selected{nb:nat}{kind:int}(
    b: !BufN(nb),
    t: !OtLayoutTable(kind, 0),
    c: &OtShapeContext(kind),
    stage: OtShapeStage,
    set: !OtFeatureSet
): OtPlanRead(kind) =
    if ot_shape_stage_equal(stage, c.requiredStage) then
        ot_stage_plan(b, t, c.language, set)
    else
        ot_stage_plan_requested(b, t, c.language, set)

implement ot_shape_plan(b, t, c, stage) =
    case+ feature_set(ot_shape_stage_tags(c.request, stage)) of
    | ~FeatureSetRejected(e) => let
            val info = ot_layout_info(t)
        in
            PlanRejected(ot_error(e, info.span))
        end
    | ~FeatureSetAccepted(set) => let
            val result = selected(b, t, c, stage, set)
            val () = ot_feature_set_dispose(set)
        in
            result
        end
