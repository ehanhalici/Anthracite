#include "font/native/ownership/font_native_test.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
#include "support/test_font_files.hats"
staload "foundation/arith.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/private/font_text_owner.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/private/font_storage.sats"
staload "font/text/font_text_abi_airlock.sats"
staload "core_runtime/text_engine_startup.sats"
#include "support/test_font_start.hats"
staload "data_font/text/font_text_draw.sats"
staload "os/process.sats"

extern fun native_source_edit_cases(f: !Font): Nat = "ext#native_source_edit_cases"
extern fun native_event_repaint_cases(): Nat = "ext#native_event_repaint_cases"
extern fun native_text_metrics_cases(f: !Font): Nat = "ext#native_text_metrics_cases"
extern fun native_visual_layout_cases(f: !Font, r: !Rend): Nat = "ext#native_visual_layout_cases"

fun bytes(s: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(s) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))

    fun copy{c,k,j:nat} .<k>. (left: int(k), s: string, b: !BufN(c), i: int(j)): void =
        if left = 0 then
            ()
        else if i < bufn_capacity(b) then let
            val () = bufn_set(b, i, cstr_byte(s, i))
        in
            copy(left - 1, s, b, i + 1)
        end else
            ()
in
    let
        val () = copy(n, s, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end

fun value(result: FontTextResult, expected: int): Nat = let
    val read = font_text_open(result)
in
    case+ read.issue of
    | FontTextReady() => test_miss(ieq(read.value, expected))
    | FontTextInactive() => 1
    | FontTextFailed() => 1
end

fun enabled(result: FontTextEnable): bool =
    case+ result of
    | ~FontTextEnabled() => true
    | ~FontTextAlreadyEnabled() => false
    | ~FontTextAssetsFailed(e) => false

fun repeated(result: FontTextEnable): Nat =
    case+ result of
    | ~FontTextAlreadyEnabled() => 0
    | ~FontTextEnabled() => 1
    | ~FontTextAssetsFailed(e) => 1

fun missing(result: FontTextEnable): Nat =
    case+ result of
    | ~FontTextAssetsFailed(e) => 0
    | ~FontTextEnabled() => 1
    | ~FontTextAlreadyEnabled() => 1

fun key{b:bool}(state: !option_vt(FontTextSession, b)): int =
    case+ state of
    | None_vt() => ~1
    | Some_vt(session) => let
            val+ FontTextSession(assets, cache, primary, fallback, metrics, spare) = session
        in
            case+ cache of
            | None_vt() => ~1
            | Some_vt(c) => let
                    val+ FontTextCache(source, layout, px, tail) = c
                in
                    buf_peek(source, 0)
                end
        end

fun cached_byte(f: !Font): int = let
    val state = font_text_take(f)
    val first = key(state)
    val () = font_text_put(f, state)
in
    first
end

(* The first text drawn makes the texture of the font. *)
fun texture_made(f: !Font, r: !Rend): Nat = let
    val b = bytes("A")
    val drawn = font_draw_buf(f, r, 20, 120, b, 1, 0xFFFFFFFFu)
    val () = buf_free(b)
in
    test_miss(igt(drawn, 0))
end

fun shared(f: !Font, r: !Rend): Nat = let
    val b = bytes("Ş İ بَّ")
    val measured = value(font_text_width(f, b, buf_len(b)), 51)
    val before = mem_live()
    val drawn = value(font_text_draw(f, r, b, buf_len(b), 20, 140, 0xFFFFFFFFu), 51)
    val width = font_width_buf(f, r, b, buf_len(b))
    val rendered = font_draw_buf(f, r, 20, 160, b, buf_len(b), 0xFFFFFFFFu)
    val unchanged =
        ieq(before, mem_live())
            andalso ieq(width, 51)
            andalso ieq(rendered, 51)
            andalso ieq(native_text_raw_width(f, r, b, buf_len(b)), 51)
    val () = buf_free(b)
in
    measured + drawn + test_miss(unchanged)
end

fun poke{n:nat}(b: !BufN(n)): void =
    if bufn_capacity(b) >= 1 then
        bufn_set(b, 0, 66)
    else
        ()

fun changed(f: !Font): Nat = let
    var b: Buf = bytes("AA")
    val first = value(font_text_width(f, b, 2), 20)
    val () = buf_index_var(b)
    val () = poke(b)
    val () = buf_unindex_var(b)
    val second = value(font_text_width(f, b, 2), 20)
    val fresh = ieq(cached_byte(f), 66)
    val () = buf_free(b)
in
    first + second + test_miss(fresh)
end

fun scaled(f: !Font, r: !Rend): Nat = let
    val b = bytes("Ş İ بَّ")
    val drawn = font_draw_scaled_buf(f, r, 20, 180, b, buf_len(b), 0xFFFFFFFFu, 3, 2)
    val restored = ieq(font_get_px(f), 16)
    val width = font_width_buf(f, r, b, buf_len(b))
    val () = buf_free(b)
in
    test_miss(igt(drawn, 51) andalso restored andalso ieq(width, 51))
end

fun tabbed(f: !Font, r: !Rend, s: string, width: int): Nat = let
    val b = bytes(s)
    val measured = value(font_text_width(f, b, buf_len(b)), width)
    val rendered = value(font_text_draw(f, r, b, buf_len(b), 20, 350, 0xFFFFFFFFu), width)
    val () = buf_free(b)
in
    measured + rendered
end

fun tabs(f: !Font, r: !Rend): Nat =
    tabbed(f, r, "A\tB", 49)
        + tabbed(f, r, "\t\t", 78)
        + tabbed(f, r, "AAAA\tB", 87)
        + tabbed(f, r, "A\r\n", 10)
        + tabbed(f, r, "\r\n", 0)

fun base_direction(f: !Font, s: string, expected: int): Nat = let
    val b = bytes(s)
    val errors: Nat = value(font_text_direction_code(f, b, buf_len(b)), expected)
    val () = buf_free(b)
in
    errors
end

fun directions(f: !Font): Nat =
    base_direction(f, "Türkçe بَّ", 0)
        + base_direction(f, "بَّ Türkçe", 1)
        + base_direction(f, "123", 0)

(* A negative length is a visible rejection: the draw answers 0. *)
fun rejected(f: !Font, r: !Rend): Nat = let
    val b = bytes("AB")
    val drawn = font_draw_at(f, r, 20, 100, b, 0, ~1, 0xFFFFFFFFu)
    val () = buf_free(b)
in
    test_miss(ieq(drawn, 0))
end

fun failed(f: !Font): Nat = let
    val error = font_text_enable(f, @{generated = "/missing-native-data", source = argument_at(6)})
in
    missing(error) + test_miss(not(font_text_active(f)))
end

fun loaded(f: !Font, r: !Rend): Nat = let
    val primary = font_use_file(f, argument_at(3))
    and fallback = font_use_fallback_file(f, argument_at(4))
    val () = font_set_px(f, 16)
    val location: NativeAssetLocation = @{generated = argument_at(5), source = argument_at(6)}
    val errors: Nat = failed(f)
    val ready = enabled(font_text_enable(f, location))
in
    (
        if primary andalso fallback andalso ready then
            errors
                + texture_made(f, r)
                + shared(f, r)
                + rejected(f, r)
                + changed(f)
                + scaled(f, r)
                + repeated(font_text_enable(f, location))
                + native_text_note_cases(f, r)
                + tabs(f, r)
                + directions(f)
                + native_text_cache_cases(f)
                + native_event_repaint_cases()
                + native_text_metrics_cases(f)
                + native_visual_layout_cases(f, r)
                + native_source_edit_cases(f)
        else
            errors + 1
    ): Nat
end

implement native_text_service_cases(r) = let
    val before = mem_live()
    val f = font_open()
    val errors: Nat = loaded(f, r)
    val () = font_close(f, r)
    val balanced = ieq(mem_live(), before)
    val result: Nat = errors + test_miss(balanced)
    val () = println!("event=native_text_service errors=", result, " balanced=", balanced)
in
    result
end

implement native_workspace_startup_case(r) = let
    val before = mem_live()
    val f = font_open()
    val started = test_font_start(f)
    val b = bytes("Native")
    val width = font_width_buf(f, r, b, buf_len(b))
    val drawn = font_draw_buf(f, r, 20, 330, b, buf_len(b), 0xFFFFFFFFu)
    val active = started andalso font_text_active(f) andalso igt(width, 0) andalso ieq(drawn, width)
    val () = buf_free(b)
    val () = font_close(f, r)
    val errors = test_miss(active andalso ieq(before, mem_live()))
    val () = println!("event=native_workspace_startup errors=", errors)
in
    errors
end
