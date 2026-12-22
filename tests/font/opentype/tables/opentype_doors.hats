(* The plain numbers of a fixture (a glyph count, a face id) as the typed ones the tables take. In
   the program a face enters typed (native_shape_cache_parse); a test names its numbers as plain
   ints, some of them bad on purpose, and each is read here once. *)
#ifndef ANTHRACITE_TEST_OPENTYPE_DOORS_HATS
#define ANTHRACITE_TEST_OPENTYPE_DOORS_HATS
staload "airlock.sats"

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

#endif
