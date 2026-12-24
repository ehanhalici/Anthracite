(* wide_contracts BYTES UNITS: UTF-8 and the UTF-16 of Windows (os_win/wide.sats) against the two files that
   verify_wide.py wrote, which say the same text in both, every character but U+0000 in it; and by hand what neither
   way may pass on: bytes that are no UTF-8, a 0 in a text, and half of a pair. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"
staload "data_text/source/text_source.sats"
staload "os/files.sats"
staload "os_win/wide.sats"

fun case_told(name: string, ok: bool): Nat = let
    val () =
        if ok then
            ()
        else
            println!("event=wide_contract status=failed case=", name)
in
    test_miss(ok)
end

(* ---- The two files -------------------------------------------------------------------- *)

fun file_of(path: string): Buf =
    case+ text_file_read(path) of
    | ~TextFile(bytes) => bytes
    | ~TextFileError(_) => let
            val () = println!("event=wide_contract status=failed reason=no_file path=", path)
        in
            buf_make(1)
        end

fun same_bytes(a: !Buf, b: !Buf): bool =
    buf_len(a) = buf_len(b) andalso buf_len(a) > 0 andalso buf_range_eq(a, 0, b, 0, buf_len(a))

(* The units of w as bytes. *)
fun bytes_of(w: Wide): Buf = let
    val+ ~WideOf(units, u) = w
    var b: Buf = buf_make(1)
    val () = buf_append_range(b, units, 0, 2 * u)
    val () = bufn_free(units)
in
    b
end

fun to_units(bytes: !Buf, units: !Buf): bool =
    case+ wide_of(bytes) of
    | ~WideRefused() => false
    | ~WideReady(w) => let
            val told = bytes_of(w)
            val ok = same_bytes(told, units)
            val () = buf_free(told)
        in
            ok
        end

fun told_exactly{m:nat | m <= SZ_MAX}(units: !BufN(m), told: &Buf >> _): bool =
    text_of_wide(units, arith_ndiv(bufn_len(units), 2), told)

fun to_bytes(bytes: !Buf, units: !Buf): bool = let
    var told: Buf = buf_make(1)
    val () = buf_index_borrow(units)
    val exact = told_exactly(units, told)
    val () = buf_unindex_borrow(units)
    val ok = same_bytes(told, bytes)
    val () = buf_free(told)
in
    exact andalso ok
end

(* ---- By hand --------------------------------------------------------------------------- *)

fun is_refused(text: string): bool =
    case+ wide_of_cstr(text) of
    | ~WideRefused() => true
    | ~WideReady(w) => let
            val () = wide_free(w)
        in
            false
        end

fun zero_is_refused(): bool = let
    var b: Buf = buf_make(4)
    val () = buf_push(b, 65)
    val () = buf_push(b, 0)
    val refused = (
        case+ wide_of(b) of
        | ~WideRefused() => true
        | ~WideReady(w) => let
                val () = wide_free(w)
            in
                false
            end
    ): bool
    val () = buf_free(b)
in
    refused
end

(* Three units, given by their bytes, are not said exactly, and the text they give is said. *)
fun roughly(
    a: ByteValue,
    b: ByteValue,
    c: ByteValue,
    d: ByteValue,
    e: ByteValue,
    f: ByteValue,
    said: string
): bool = let
    val units = bufn_make(6)
    val () = (bufn_set(units, 0, a); bufn_set(units, 1, b); bufn_set(units, 2, c))
    val () = (bufn_set(units, 3, d); bufn_set(units, 4, e); bufn_set(units, 5, f))
    var told: Buf = buf_make(1)
    val exact = text_of_wide(units, 3, told)
    val () = bufn_free(units)
    val () = buf_terminate(told)
    val ok = buf_has_str_at(told, 0, said) andalso buf_len(told) = cstr_len(said)
    val () = buf_free(told)
in
    not(exact) andalso ok
end

(* The parts: units of 0, no text at all, and what stands behind the units. *)
fun empty_ends(): bool =
    case+ wide_of_cstr("") of
    | ~WideRefused() => false
    | ~WideReady(w) => let
            val+ WideOf(units, u) = w
            val ok = u = 0 andalso bufn_get(units, 0) = 0 andalso bufn_get(units, 1) = 0
            val () = wide_free(w)
        in
            ok
        end

implement main0(argc, argv) = let
    val () = assertloc(argc = 3)
    val bytes = file_of(argv[1])
    val units = file_of(argv[2])
    val misses = case_told("to_units", to_units(bytes, units))
    val misses = misses + case_told("to_bytes", to_bytes(bytes, units))
    val () = (buf_free(bytes); buf_free(units))
    val misses = misses + case_told("empty", empty_ends())
    val misses = misses + case_told("zero", zero_is_refused())
    val misses = misses + case_told("lone_continuation", is_refused("a\200b"))
    val misses = misses + case_told("cut_short", is_refused("a\342\202"))
    val misses = misses + case_told("overlong", is_refused("\300\257"))
    val misses = misses + case_told("surrogate_in_utf8", is_refused("\355\240\200"))
    val misses = misses + case_told("beyond_unicode", is_refused("\364\220\200\200"))
    val misses = misses + case_told("high_alone", roughly(65, 0, 0, 216, 66, 0, "A\357\277\275B"))
    val misses = misses + case_told("low_alone", roughly(65, 0, 0, 220, 66, 0, "A\357\277\275B"))
    val misses = misses + case_told("high_last", roughly(65, 0, 66, 0, 255, 219, "AB\357\277\275"))
    val misses =
        misses
            + case_told("turned_round", roughly(0, 220, 0, 216, 66, 0, "\357\277\275\357\277\275B"))
    val () = println!("wide_contracts misses=", misses)
in
    assertloc(misses = 0)
end
