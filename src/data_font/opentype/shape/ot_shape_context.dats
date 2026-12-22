#include "data_font/opentype/shape/ot_shape_internal.hats"
staload "os/cstr.sats"

(* Byte index i < c holds from the invariant i + n <= c; a tag list is at most 64 bytes, so the
   index stays below 64 and its successor adds without a check. *)
fun copy{c,i,n,k:nat | i + n <= c; i + n <= k; i + n <= 64} .<n>. (
    left: int(n),
    text: string(k),
    b: !BufN(c),
    index: int(i)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = bufn_set(b, index, str_byte(text, index))
    in
        copy(left - 1, text, b, index + 1)
    end

(* n bytes; one spare byte keeps an empty table allocated. *)
fn bytes_store{n:nat}(n: int(n)):<1> [c:nat | n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(n)

fn feature_set_of{n:nat | n <= 64}(text: string(n), size: int(n)):<1> OtFeatureSetRead = let
    val b = bytes_store(size)
    val () = copy(size, text, b, 0)
    val () = bufn_set_len(b, size)
in
    ot_feature_set_parse(buf_index_close(b))
end

(* The text is a literal of the recipe: its length is the index of its type. *)
fn feature_set{n:nat | n <= 64}(text: string(n)):<1> OtFeatureSetRead =
    feature_set_of(text, g1uint2int_size_int(string1_length(text)))

(* The first stage whose tag list names the required feature; a list that does not parse names
   no tag, so the search goes on with the next stage. *)
fun required_stage{kind:int}{n,i:nat | i + n <= 9} .<n>. (
    left: int(n),
    domain: OtLayoutDomain(kind),
    r: OtShapeRequest,
    tag: OtTag,
    index: int(i)
):<1> OtShapeStage =
    if left = 0 then
        ot_shape_stage_of(domain, r.profile, 0)
    else let
        val stage = ot_shape_stage_of(domain, r.profile, index)
    in
        case+ feature_set(ot_shape_stage_tags(r, stage)) of
        | ~FeatureSetRejected(e) => required_stage(left - 1, domain, r, tag, index + 1)
        | ~FeatureSetAccepted(set) => let
                val named = ot_feature_set_contains(set, tag)
                val () = ot_feature_set_dispose(set)
            in
                if named then
                    stage
                else
                    required_stage(left - 1, domain, r, tag, index + 1)
            end
    end

fn language{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    script: OtChildOf(m),
    request: OtShapeLanguage
):<1> OtChildOf(m) =
    case+ request of
    | ShapeDefaultLanguage() => ot_language_default_of{nb,m}(b, script)

fun required{nb,m:nat | m <= nb}(b: !BufN(nb), l: OtChildOf(m)):<1> OtRecordIndexOf =
    case+ l.kind of
    | ChildPresent() => let
            val info = ot_language_info_in{nb,m}(b, l.span)
        in
            info.required
        end
    | ChildMissing() => OT_INDEX_MISS
    | ChildInvalid() => OT_INDEX_MISS

implement ot_shape_context{kind}{nb,m}(b, t, domain, r, masks) = let
    val info = ot_layout_table_info(t)
    val scripts = info.scripts
    val features = info.features
    val script = ot_script_select_of{nb,m}(b, scripts, r.script)
    val language = language{nb,m}(b, script, r.language)
    val required = required{nb,m}(b, language)
    val stage =
        if required.found then
            required_stage(
                ot_shape_stage_count(domain, r.profile),
                domain,
                r,
                ot_record_tag_at{nb,m}(b, features, required.index),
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

fn selected{kind:int}{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !OtLayoutTableOf(kind, m),
    c: &OtShapeContext(kind, m),
    stage: OtShapeStage,
    set: !OtFeatureSet
):<1> OtPlanRead(kind) =
    if ot_shape_stage_equal(stage, c.requiredStage) then
        ot_stage_plan_of{kind}{nb,m}(b, t, c.language, set)
    else
        ot_stage_plan_requested_of{kind}{nb,m}(b, t, c.language, set)

implement ot_shape_plan{kind}{nb,m}(b, t, c, stage) =
    case+ feature_set(ot_shape_stage_tags(c.request, stage)) of
    | ~FeatureSetRejected(e) => let
            val info = ot_layout_table_info(t)
        in
            PlanRejected(ot_error(e, info.span))
        end
    | ~FeatureSetAccepted(set) => let
            val result = selected{kind}{nb,m}(b, t, c, stage, set)
            val () = ot_feature_set_dispose(set)
        in
            result
        end
