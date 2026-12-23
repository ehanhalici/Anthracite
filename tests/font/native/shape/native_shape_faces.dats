#include "font/native/shape/native_shape_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "os/fs.sats"
staload "data_font/resources/face_id.sats"
staload "os/cstr.sats"

fun native_shape_cache_parse_t(b: !Buf, info: SfntInfo, font: FaceId): NativeShapeCacheRead = let
    val () = buf_index_borrow(b)
    val r = native_shape_cache_parse(b, info, font)
    val () = buf_unindex_borrow(b)
in
    r
end

fun native_shape_plan_parse_t(
    b: !Buf,
    cache: !NativeShapeCache,
    request: OtShapeRequest,
    masks: OtShapeMasks
): NativeShapePlanRead = let
    val () = buf_index_borrow(b)
    val r = native_shape_plan_parse(b, cache, request, masks)
    val () = buf_unindex_borrow(b)
in
    r
end

fun native_shape_plan_take_t(
    b: !Buf,
    cache: !NativeShapeCache,
    request: OtShapeRequest,
    masks: OtShapeMasks
): NativeShapePlanRead = let
    val () = buf_index_borrow(b)
    val r = native_shape_plan_take(b, cache, request, masks)
    val () = buf_unindex_borrow(b)
in
    r
end

fun examples(
    face: !SfntFace,
    cache: !NativeShapeCache,
    plan: !NativeShapePlan,
    data: !NativeShapeData,
    n: !NormalizationData,
    mcm: !PropertyMap(9),
    profile: OtShapeProfile
): Nat =
    case+ profile of
    | ShapeCommonHorizontal() =>
        native_test_example(
            face,
            cache,
            plan,
            data,
            n,
            mcm,
            "Ş İ",
            "0120 0269 0000 0000 0003 0269 0000 0000 00F2 0269 0000 0000"
        )
            + native_test_example(
                face,
                cache,
                plan,
                data,
                n,
                mcm,
                "a‍b",
                "0044 0269 0000 0000 0000 0000 0000 0000 0045 0269 0000 0000"
            )
    | ShapeArabicHorizontal() =>
        native_test_example(
            face,
            cache,
            plan,
            data,
            n,
            mcm,
            "بَب",
            "0013 011A 0000 0000 0141 0000 0048 FFE0 017A 0000 003D FF48 000F 0345 0000 0000 0141 0000 015A FFE0"
        )
            + native_test_example(
                face,
                cache,
                plan,
                data,
                n,
                mcm,
                "بَّ",
                "000E 0317 0000 0000 0141 0000 013B FFE0 0174 0000 011E FEEC 017A 0000 0110 FF53"
            )
            + native_test_example(
                face,
                cache,
                plan,
                data,
                n,
                mcm,
                "بَّ",
                "000E 0317 0000 0000 0141 0000 013B FFE0 0174 0000 011E FEEC 017A 0000 0110 FF53"
            )

fun other(profile: OtShapeProfile): OtShapeProfile =
    case+ profile of
    | ShapeCommonHorizontal() => ShapeArabicHorizontal()
    | ShapeArabicHorizontal() => ShapeCommonHorizontal()

(* A kept plan is handed back for an equal request and must shape identically;
   a different request misses and parses its own plan. *)
fun reused(
    face: !SfntFace,
    cache: !NativeShapeCache,
    data: !NativeShapeData,
    n: !NormalizationData,
    mcm: !PropertyMap(9),
    profile: OtShapeProfile
): Nat = let
    val+ SfntFace(b, info, _) = face
    val kept = native_shape_plans_count(cache)
    val miss = (
        case+ native_shape_plan_take_t(
            b,
            cache,
            native_test_request(other(profile)),
            native_test_masks()
        ) of
        | ~NativePlanRejected(e) => 0
        | ~NativePlanImageShort() => 0
        | ~NativePlanAccepted(plan) => let
                val () = native_shape_plan_dispose(plan)
            in
                0
            end
    ): Nat
    val still = native_shape_plans_count(cache)
in
    case+ native_shape_plan_take_t(b, cache, native_test_request(profile), native_test_masks()) of
    | ~NativePlanRejected(e) => 1
    | ~NativePlanImageShort() => 1
    | ~NativePlanAccepted(plan) => let
            val taken = native_shape_plans_count(cache)
            val errors: Nat = examples(face, cache, plan, data, n, mcm, profile)
            val () = native_shape_plan_keep(cache, plan)
            val counts = test_miss(ieq(kept, 1)
                andalso ieq(still, 1)
                andalso ieq(taken, 0)
                andalso ieq(native_shape_plans_count(cache), 1))
            val () = println!(
                "event=native_plan_cache kept=",
                kept,
                " after_miss=",
                still,
                " taken=",
                taken,
                " errors=",
                errors
            )
        in
            miss + errors + counts
        end
end

(* A plan parsed over an image shorter than the one the cache was parsed from is refused as such. *)
fun plan_shortened(cache: !NativeShapeCache, profile: OtShapeProfile): Nat = let
    val short = buf_make(16)
    val r =
        native_shape_plan_parse_t(short, cache, native_test_request(profile), native_test_masks())
    val () = buf_free(short)
in
    case+ r of
    | ~NativePlanImageShort() => 0
    | ~NativePlanRejected(e) => 1
    | ~NativePlanAccepted(plan) => let
            val () = native_shape_plan_dispose(plan)
        in
            1
        end
end

fun planned(
    face: !SfntFace,
    cache: !NativeShapeCache,
    data: !NativeShapeData,
    n: !NormalizationData,
    mcm: !PropertyMap(9),
    profile: OtShapeProfile
): Nat = let
    val+ SfntFace(b, info, _) = face
in
    case+ native_shape_plan_parse_t(b, cache, native_test_request(profile), native_test_masks()) of
    | ~NativePlanRejected(e) => 1
    | ~NativePlanImageShort() => 1
    | ~NativePlanAccepted(plan) => let
            val errors: Nat = examples(face, cache, plan, data, n, mcm, profile)
            val () = native_shape_plan_keep(cache, plan)
        in
            errors + reused(face, cache, data, n, mcm, profile) + plan_shortened(cache, profile)
        end
end

fun cached(
    face: !SfntFace,
    data: !NativeShapeData,
    n: !NormalizationData,
    mcm: !PropertyMap(9),
    profile: OtShapeProfile
): Nat = let
    val+ SfntFace(b, info, _) = face
in
    case+ native_shape_cache_parse_t(b, info, 3) of
    | ~NativeCacheRejected(e) => 1
    | ~NativeCacheAccepted(cache) => let
            val errors: Nat = planned(face, cache, data, n, mcm, profile)
            val () = native_shape_cache_dispose(cache)
        in
            errors
        end
end

fun loaded(
    path: string,
    data: !NativeShapeData,
    n: !NormalizationData,
    mcm: !PropertyMap(9),
    profile: OtShapeProfile
): Nat =
    case+ sfnt_open_read(text_file_read(path)) of
    | ~RejectedSfnt(e) => 1
    | ~LoadedSfnt(face) => let
            val errors: Nat = cached(face, data, n, mcm, profile)
            val () = sfnt_dispose(face)
        in
            errors
        end

implement native_test_faces(data, n, mcm) =
    loaded(c_argv(1), data, n, mcm, ShapeCommonHorizontal())
        + loaded(c_argv(2), data, n, mcm, ShapeArabicHorizontal())
