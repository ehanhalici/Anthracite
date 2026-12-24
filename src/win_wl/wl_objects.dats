#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_wire.sats"
#include "mem_array.hats"

(* The first number of the compositor, 0xff000000 as the word it comes in. *)
#define GIVEN_FIRST ~16777216

(* Object 1. *)
#define DISPLAY_PLACE 1

fn row_none():<> ObjectRow = @{face = IF_wl_display(), life = LifeNone(), rank = 0}

fn row_of{k:int}(face: Interface(k), life: ObjectLife):<> ObjectRow =
    @{face = face, life = life, rank = 0}

implement objects_make() = let
    val table = mem_array_make_elt<ObjectRow>(i2sz(ALL_OBJECTS), row_none())
    val () = table[DISPLAY_PLACE] := row_of(IF_wl_display(), LifeHere())
in
    table
end

implement objects_free(table) = mem_array_free<ObjectRow>(table, i2sz(ALL_OBJECTS))

implement object_none(face) = @{face = face, id = 0}

implement object_is(object) = object.id <> 0

implement object_word(object) = word_of(object.id)

implement object_has(object, id) = word_is(id, object.id)

fn place_of{w:int}(id: int(w)):<> [i:int | ~1 <= i; i < ALL_OBJECTS] int(i) =
    if id > 0 then
        (if id < OWN_OBJECTS then id else ~1)
    else if id >= GIVEN_FIRST then (
        if id < GIVEN_FIRST + (ALL_OBJECTS - OWN_OBJECTS) then
            id - GIVEN_FIRST + OWN_OBJECTS
        else
            ~1
    ) else
        ~1

implement object_place(id) = place_of(id.bits)

(* An object of the compositor's, by the number it gave. *)
fn object_numbered{k:int}(face: Interface(k), id: Word):<> ObjectOr0(k) = let
    val bits = id.bits
in
    @{face = face, id = bits}
end

implement object_row(table, i) = table[i]

fn is_free(row: ObjectRow):<> bool =
    case+ row.life of
    | LifeNone() => true
    | LifeHere() => false
    | LifeGone() => false

(* The first free place of the program's from i on; OWN_OBJECTS when there is none. *)
fun free_from{i:pos | i <= OWN_OBJECTS} .<OWN_OBJECTS-i>. (
    table: !ObjectTable,
    i: int(i)
):<> [j:pos | i <= j; j <= OWN_OBJECTS] int(j) =
    if i >= OWN_OBJECTS then
        OWN_OBJECTS
    else if is_free(table[i]) then
        i
    else
        free_from(table, i + 1)

implement object_new(table, face) = let
    val i = free_from(table, 1)
in
    if i < OWN_OBJECTS then let
        val () = table[i] := row_of(face, LifeHere())
    in
        @{face = face, id = i}
    end else
        @{face = face, id = 0}
end

fun room_from{i:pos | i <= OWN_OBJECTS}{n:nat} .<n>. (
    table: !ObjectTable,
    i: int(i),
    n: int(n)
):<> bool =
    if n = 0 then
        true
    else let
        val j = free_from(table, i)
    in
        if j < OWN_OBJECTS then
            room_from(table, j + 1, n - 1)
        else
            false
    end

implement object_room(table, n) = room_from(table, 1, n)

implement object_given(table, face, id) = let
    val i = object_place(id)
in
    if i >= OWN_OBJECTS then let
        val () = table[i] := row_of(face, LifeHere())
    in
        object_numbered(face, id)
    end else
        @{face = face, id = 0}
end

fn is_here(row: ObjectRow):<> bool =
    case+ row.life of
    | LifeHere() => true
    | LifeNone() => false
    | LifeGone() => false

implement object_known(table, face, id) = let
    val i = object_place(id)
in
    if i < OWN_OBJECTS then
        @{face = face, id = 0}
    else if is_here(table[i]) then
        object_numbered(face, id)
    else
        @{face = face, id = 0}
end

implement object_gone(table, object) = let
    val i = place_of(object.id)
in
    if i > DISPLAY_PLACE then
        table[i] := row_of(object.face, LifeGone())
    else
        ()
end

implement object_forgotten(table, id) = let
    val i = object_place(id)
in
    if i > DISPLAY_PLACE then let
        val row = table[i]
    in
        case+ row.life of
        | LifeGone() => table[i] := row_none()
        | LifeHere() => ()
        | LifeNone() => ()
    end else
        ()
end

implement object_rank(table, object) = let
    val i = place_of(object.id)
in
    if i >= 0 then let
        val row = table[i]
    in
        row.rank
    end else
        0
end

implement object_ranked(table, id, rank) = let
    val i = object_place(id)
in
    if i >= 0 then let
        val row = table[i]
    in
        if rank > row.rank then
            table[i] := @{face = row.face, life = row.life, rank = rank}
        else
            ()
    end else
        ()
end
