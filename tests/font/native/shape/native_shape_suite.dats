#include "font/native/shape/native_shape_test.hats"
#include "support/test_errors.hats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"

fun modifier(data: !NativeShapeData, n: !NormalizationData): Nat =
    case+ property_load(text_file_read(argument_at(8)), ModifierMarkProperty()) of
    | ~PropertyRejected(e) => 1
    | ~PropertyLoaded(mcm) => let
            val errors: Nat = native_test_faces(data, n, mcm)
            val () = property_dispose(mcm)
        in
            errors
        end

fun normalized(data: !NativeShapeData): Nat =
    case+ normalization_load(text_file_read(argument_at(5))) of
    | ~NormalizationRejected(e) => 1
    | ~NormalizationLoaded(n) => let
            val errors: Nat = modifier(data, n)
            val () = normalization_dispose(n)
        in
            errors
        end

implement native_test_suite() =
    case+ native_test_data() of
    | ~None_vt() => 1
    | ~Some_vt(data) => let
            val errors: Nat = normalized(data)
            val () = native_shape_data_dispose(data)
        in
            errors
        end
