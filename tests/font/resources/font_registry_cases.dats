#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_registry.sats"
staload "data_font/resources/font_embedded.sats"
staload "font/native/ownership/font_native_contracts.sats"

fun unique(first: int, second: int, third: int): bool =
    igt(first, 0) andalso igt(second, first) andalso igt(third, second)

(* The copy of an embedded face takes its size and the 0 after it, no more. *)
fun embedded_copy_fits():<1> bool =
    case+ embedded_font_read(embedded_font_default_ref()) of
    | ~EmbeddedImage(image) => let
            val fits = ieq(buf_cap(image), buf_len(image) + 1)
            val () = buf_free(image)
        in
            fits
        end
    | ~EmbeddedAbsent() => false
    | ~EmbeddedNoTable() => false
    | ~EmbeddedNegativeSize() => false

implement native_font_registry_cases() = let
    val first = (font_registry_next()).id
    val second = (font_registry_next()).id
    val third = (font_registry_next()).id
    val f = font_open()
    val g = font_open()
    val allocated = font_registry_id(f)
    and other = font_registry_id(g)
    val () = font_free(f)
    val () = font_free(g)
    val fourth = (font_registry_next()).id
    (* An embedded face reference that is not in the table reads as ~1. *)
    val absent = ieq(embedded_font_find("embedded:no-such-face"), ~1)
    val fits = embedded_copy_fits()
    val ok =
        absent
            andalso fits
            andalso unique(first, second, third)
            andalso igt(allocated, 0)
            andalso igt(other, allocated)
            andalso igt(fourth, third)
    val () = println!("event=native_font_registry unique=", ok, " allocated=", allocated + 0)
in
    if ok then 0 else 1
end
