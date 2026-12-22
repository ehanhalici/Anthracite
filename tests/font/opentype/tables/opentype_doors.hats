(* The plain numbers of a fixture (a glyph count, a face id) as the typed ones the tables take. In
   the program a face enters typed (native_shape_cache_parse); a test names its numbers as plain
   ints, some of them bad on purpose, and each is read here once. *)
#ifndef ANTHRACITE_TEST_OPENTYPE_DOORS_HATS
#define ANTHRACITE_TEST_OPENTYPE_DOORS_HATS
staload "airlock.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"

(* The count itself inside 1..65535, 0 (never a valid count) for a count outside it. *)
fn ot_glyph_domain_of(glyphs: int):<> [g:int | 0 <= g; g <= 65535] int(g) = let
    val g = airlock_int(glyphs)
in
    if g <= 0 then 0 else if g <= 65535 then g else 0
end

(* The face id itself from 1 on, 0 (no face) for any other. *)
fn ot_face_id_of(font: int):<> [i:nat] int(i) = let
    val i = airlock_int(font)
in
    if i <= 0 then 0 else i
end

fn ot_test_broken(): Nat = let
    val () = println!("event=test_fixture status=rejected reason=negative_span")
    val () = anth_die_void()
in
    0
end

(* A natural of a fixture. No span or offset can be written with a negative number, so a fixture
   that has one is broken. *)
fn ot_test_nat(value: int): Nat = let
    val v = airlock_int(value)
in
    if v >= 0 then v else ot_test_broken()
end

(* The bytes of a fixture image from an offset on. *)
fn ot_test_span_from(b: !Buf, offset: Nat): OtSpan =
    @{offset = offset, length = ot_test_nat(buf_len(b) - offset)}

(* The child of a stored descriptor; the program reads one from a span bound to its image. *)
fn ot_test_child(parent: OtSpan, relative: int, floor: int): OtChild = let
    val s = ot_span_lift(parent)
in
    if ot_span_in(SZ_MAX_VALUE, s) then
        ot_optional_child(s, airlock_int(relative), airlock_int(floor))
    else
        @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
end

(* Count rows of stride bytes after header bytes fit in the span. *)
fn ot_rows_fit(span: OtSpan, header: int, count: int, stride: int):<> bool = let
    val length = llint_of_any_int(span.length)
    and head = llint_of_any_int(header)
    and step = llint_of_any_int(stride)
in
    if head < 0LL then
        false
    else if head > length then
        false
    else if count < 0 then
        false
    else if step <= 0LL then
        false
    else
        llint_of_any_int(count) <= llint_ndiv(llint_sub(length, head), step)
end

#endif
