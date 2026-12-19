staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"

(* Number of stages of the recipe: 1 for positioning, 2 or 9 for substitution. *)
fun ot_shape_stage_count{kind:int}(
    domain: OtLayoutDomain(kind),
    profile: OtShapeProfile
):<> [n:int | 1 <= n; n <= 9] int(n)
fun ot_shape_stage_of{kind:int}{i:nat | i <= 9}(
    domain: OtLayoutDomain(kind),
    profile: OtShapeProfile,
    index: int(i)
):<1> OtShapeStage
(* The tag list of a stage: literal text of at most 64 bytes (16 tags). *)
fun ot_shape_stage_tags(request: OtShapeRequest, stage: OtShapeStage):<> [n:nat | n <= 64] string(n)
fun ot_shape_feature_selection(tag: OtTag, masks: OtShapeMasks):<> GlyphSelection
fun ot_shape_masks_valid(masks: OtShapeMasks):<1> bool
