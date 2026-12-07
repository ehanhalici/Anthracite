#include "data_font/native/shape/native_shape_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

fun positions{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    t: !NativePositioningOf(m),
    sub: NativeSubPlan,
    info: NativePlanInfo
): NativeShapePlanRead =
    case+ native_shape_pos_plan{nb,m}(b, t, info) of
    | ~NativePosPlanRejected(e) => let
            val () = native_shape_sub_plan_dispose(sub)
        in
            NativePlanRejected(e)
        end
    | ~NativePosPlanAccepted(pos) => NativePlanAccepted(NativeShapePlan(sub, pos, info))

fun planned{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    sub: !NativeSubstitutionOf(m),
    pos: !NativePositioningOf(m),
    info: NativePlanInfo
): NativeShapePlanRead =
    case+ native_shape_sub_plan{nb,m}(b, sub, info) of
    | ~NativeSubPlanRejected(e) => NativePlanRejected(e)
    | ~NativeSubPlanAccepted(s) => positions{nb,m}(b, pos, s, info)

(* The cache was parsed from the first m bytes of its image: a plan is parsed with an image of nb >= m bytes
   only. The one comparison of a plan parse, after which every span of the layout tables is a proven read. *)
fun plan_fits{nb,m:nat}(b: !BufN(nb), m: int(m)): bool(m <= nb) = m <= bufn_capacity(b)

fun plan_refused(): NativeShapePlanRead = let
    val () = native_shape_image_refused()
in
    NativePlanRejected(ot_error(OtBounds(), @{offset = 0, length = 0}))
end

fun parse_checked{nb,m:nat}(
    b: !BufN(nb),
    image: int(m),
    sub: !NativeSubstitutionOf(m),
    pos: !NativePositioningOf(m),
    info: NativePlanInfo
): NativeShapePlanRead =
    if plan_fits(b, image) then
        planned{nb,m}(b, sub, pos, info)
    else
        plan_refused()

implement native_shape_plan_parse(b, cache, request, masks) = let
    val+ NativeShapeCache(meta, sub, pos, face, plans) = cache
    val+ NativeShapeMetadata(image, md) = meta
    val info: NativePlanInfo = @{face = face, request = request, masks = masks}
in
    if ot_shape_masks_valid(masks) then
        parse_checked(b, image, sub, pos, info)
    else
        NativePlanRejected(ot_error(OtReference(), @{offset = 0, length = 0}))
end

implement native_shape_plan_dispose(plan) = let
    val+ ~NativeShapePlan(sub, pos, info) = plan
    val () = native_shape_sub_plan_dispose(sub)
in
    native_shape_pos_plan_dispose(pos)
end

fun profile_eq(a: OtShapeProfile, b: OtShapeProfile): bool =
    case+ a of
    | ShapeCommonHorizontal() => (
            case+ b of
            | ShapeCommonHorizontal() => true
            | ShapeArabicHorizontal() => false
        )
    | ShapeArabicHorizontal() => (
            case+ b of
            | ShapeCommonHorizontal() => false
            | ShapeArabicHorizontal() => true
        )

fun direction_eq(a: OtShapeDirection, b: OtShapeDirection): bool =
    case+ a of
    | ShapeLTR() => (
            case+ b of
            | ShapeLTR() => true
            | ShapeRTL() => false
        )
    | ShapeRTL() => (
            case+ b of
            | ShapeLTR() => false
            | ShapeRTL() => true
        )

fun language_eq(a: OtShapeLanguage, b: OtShapeLanguage): bool =
    case+ a of
    | ShapeDefaultLanguage() => (
            case+ b of
            | ShapeDefaultLanguage() => true
        )

fun masks_eq(a: OtShapeMasks, b: OtShapeMasks): bool =
    a.initial = b.initial
        andalso a.medial = b.medial
        andalso a.final = b.final
        andalso a.isolated = b.isolated
        andalso a.mirror = b.mirror

fun info_matches(info: NativePlanInfo, request: OtShapeRequest, masks: OtShapeMasks): bool =
    profile_eq(info.request.profile, request.profile)
        andalso ieq(info.request.script.code, request.script.code)
        andalso language_eq(info.request.language, request.language)
        andalso direction_eq(info.request.direction, request.direction)
        andalso masks_eq(info.masks, masks)

fun plan_matches(plan: !NativeShapePlan, request: OtShapeRequest, masks: OtShapeMasks): bool = let
    val+ NativeShapePlan(sub, pos, info) = plan
in
    info_matches(info, request, masks)
end

(* Removes and returns the first matching plan; the rest keep their order. *)
fun extract{n:nat} .<n>. (
    plans: &NativePlans(n) >> [m:nat | m <= n] NativePlans(m),
    request: OtShapeRequest,
    masks: OtShapeMasks
): Option_vt(NativeShapePlan) =
    case+ plans of
    | NativePlansEmpty() => None_vt()
    | @NativePlansCons(plan, rest) => let
            val hit = plan_matches(plan, request, masks)
        in
            if hit then let
                prval () = fold@(plans)
            in
                case+ plans of
                | ~NativePlansCons(found, tail) => let
                        val () = plans := tail
                    in
                        Some_vt(found)
                    end
                | ~NativePlansEmpty() => let
                        val () = plans := NativePlansEmpty()
                    in
                        None_vt()
                    end
            end else let
                val result = extract(rest, request, masks)
                prval () = fold@(plans)
            in
                result
            end
        end

fun plans_dispose{n:nat} .<n>. (plans: NativePlans(n)): void =
    case+ plans of
    | ~NativePlansEmpty() => ()
    | ~NativePlansCons(plan, rest) => let
            val () = native_shape_plan_dispose(plan)
        in
            plans_dispose(rest)
        end

implement native_shape_plans_dispose(plans) = plans_dispose(plans)

fun plans_length{n,a:nat | a + n <= NATIVE_PLAN_CACHE_ENTRIES} .<n>. (
    plans: !NativePlans(n),
    acc: int(a)
): int(a + n) =
    case+ plans of
    | NativePlansEmpty() => acc
    | NativePlansCons(plan, rest) => plans_length(rest, acc + 1)

fun truncate{n,k:nat} .<n>. (
    left: int(k),
    plans: &NativePlans(n) >> [m:nat | m <= k] NativePlans(m)
): void =
    case+ plans of
    | NativePlansEmpty() => ()
    | @NativePlansCons(plan, rest) =>
        if left = 0 then let
            prval () = fold@(plans)
        in
            case+ plans of
            | ~NativePlansCons(plan2, tail) => let
                    val () = native_shape_plan_dispose(plan2)
                    val () = plans := NativePlansEmpty()
                in
                    plans_dispose(tail)
                end
            | ~NativePlansEmpty() => plans := NativePlansEmpty()
        end else let
            val () = truncate(left - 1, rest)
            prval () = fold@(plans)
        in
            ()
        end

implement native_shape_plan_take(b, cache, request, masks) = let
    val+ @NativeShapeCache(m, sub, pos, face, plans) = cache
    val found = extract(plans, request, masks)
    prval () = fold@(cache)
in
    case+ found of
    | ~Some_vt(plan) => NativePlanAccepted(plan)
    | ~None_vt() => native_shape_plan_parse(b, cache, request, masks)
end

implement native_shape_plan_keep(cache, plan) = let
    val+ @NativeShapeCache(m, sub, pos, face, plans) = cache
    val () = plans := NativePlansCons(plan, plans)
    val () = truncate(NATIVE_PLAN_CACHE_ENTRIES, plans)
    prval () = fold@(cache)
in
    ()
end

implement native_shape_plans_count(cache) = let
    val+ NativeShapeCache(m, sub, pos, face, plans) = cache
in
    plans_length(plans, 0)
end
