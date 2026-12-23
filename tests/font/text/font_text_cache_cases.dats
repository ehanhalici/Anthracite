#include "font/native/ownership/font_native_test.hats"
#include "./../../support/test_compare.hats"
#include "./../../support/test_bytes.hats"
#include "support/test_errors.hats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/private/font_text_owner.sats"
staload "core_runtime/event_repaint.sats"
staload "core_platform/input.sats"
#include "./../../support/test_fill.hats"

fun exhausted(): int = anth_die_int()

fun links{n:nat} .<n>. (chain: !FontTextChain(n), acc: int): int =
    case+ chain of
    | FontTextEnd() => acc
    | FontTextLink(key, layout, px, tail) => links(tail, acc + 1)

fun count{b:bool}(slot: !option_vt(FontTextCache, b)): int =
    case+ slot of
    | None_vt() => 0
    | Some_vt(cache) => let
            val+ FontTextCache(key, layout, px, tail) = cache
        in
            links(tail, 1)
        end

fun entries(f: !Font): int = let
    val state = font_text_take(f)
    val total =
        case+ state of
        | None_vt() => 0
        | Some_vt(session) => let
                val+ FontTextSession(assets, cache, primary, fallback, metrics, spare) = session
            in
                count(cache)
            end
    val () = font_text_put(f, state)
in
    total
end

fun put_pair{n:nat}(b: !BufN(n), x: int, y: int): void =
    if bufn_capacity(b) >= 2 then (
        bufn_set(b, 0, test_byte(x));
        bufn_set(b, 1, test_byte(y))
    ) else
        ()

fun fill{n:nat} .<n>. (left: int(n), f: !Font, b: &Buf >> _, i: int): void =
    if left > 0 then let
        val () = buf_index_var(b)
        val () = put_pair(b, 65 + (i % 26), 65 + (i / 26))
        val () = buf_unindex_var(b)
        val () = test_fill(b)
        val read = font_text_open(font_text_width(f, b, 2))
        val width =
            case+ read.issue of
            | FontTextReady() => read.value
            | FontTextInactive() => exhausted()
            | FontTextFailed() => exhausted()
    in
        fill(left - 1, f, b, i + 1)
    end else
        ()

implement native_text_cache_cases(f) = let
    val before = entries(f)
    var b: Buf = buf_make(2)
    val () = fill(3, f, b, 0)
    val warm = entries(f)
    val () = fill(3, f, b, 0)
    val reused = entries(f)
    val () = fill(160, f, b, 0)
    val bounded = entries(f)
    val () = buf_free(b)
    val errors = test_miss(ige(warm, before) andalso ieq(warm, reused) andalso ieq(bounded, 128))
    val () = println!("event=native_text_cache errors=", errors, " entries=", bounded)
in
    errors
end
