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

implement native_font_registry_cases() = let
    val first = font_registry_next()
    val second = font_registry_next()
    val third = font_registry_next()
    val f = font_open()
    val g = font_open()
    val allocated = font_registry_id(f)
    and other = font_registry_id(g)
    val () = font_free(f)
    val () = font_free(g)
    val fourth = font_registry_next()
    (* A negative pixel size is rejected visibly: the stored size stays. *)
    val h = font_open()
    val before = font_get_px(h)
    val () = font_set_px_val(h, ~5)
    val rejected = ieq(font_get_px(h), before)
    val () = font_free(h)
    (* An embedded face reference that is not in the table reads as ~1. *)
    val absent = ieq(embedded_font_find("embedded:no-such-face"), ~1)
    val ok =
        rejected
            andalso absent
            andalso unique(first, second, third)
            andalso igt(allocated, 0)
            andalso igt(other, allocated)
            andalso igt(fourth, third)
    val () = println!("event=native_font_registry unique=", ok, " allocated=", allocated + 0)
in
    if ok then 0 else 1
end
