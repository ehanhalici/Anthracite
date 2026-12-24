(* The objects of the connection. Each has a number: the program numbers what it asks for from 2 on (1 is the
   display), the compositor what it hands over from 0xff000000 on. A number stays taken after its object is
   gone, until the compositor says that nothing on its way uses it any more (delete_id): an old event never
   reaches a new object. The lowest free number is always the next, as the protocol asks. Pure. *)
staload "foundation/arith.sats"
staload "mem.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_wire.sats"

(* An object of interface k; its number is 0 when there is none. *)
typedef ObjectAt(k:int,w:int) = @{
    face = Interface(k),
    id = int(w)
}

typedef ObjectOr0(k:int) = [w:int | I32_MIN <= w; w <= I32_MAX] ObjectAt(k, w)
typedef Object(k:int) = [w:int | I32_MIN <= w; w <= I32_MAX; w != 0] ObjectAt(k, w)

(* Room for 63 objects of the program and 32 of the compositor. *)
stadef OWN_OBJECTS = 64
stadef ALL_OBJECTS = 96

macdef OWN_OBJECTS = 64
macdef ALL_OBJECTS = 96

datatype ObjectLife =
    | LifeNone
    | LifeHere
    (* it is gone, its number is not free yet *)
    | LifeGone

(* How good the best text form of an offered selection is (win_wl/wl_client.sats); 0 on every other
   object. *)
typedef FormRank = natLt(8)

typedef ObjectRow = @{
    face = AnyInterface,
    life = ObjectLife,
    rank = FormRank
}

vtypedef ObjectTable = [l:addr] arrayptr(ObjectRow, l, ALL_OBJECTS)

(* The display alone. *)
fun objects_make():<1> ObjectTable
fun objects_free(table: ObjectTable):<1> void

fun object_none{k:int}(face: Interface(k)):<> ObjectAt(k, 0)
fun object_is{k,w:int}(object: ObjectAt(k, w)):<> bool(w != 0)

(* Its number as a word, and whether a word is it. *)
fun object_word{k:int}(object: ObjectOr0(k)):<> Word
fun object_has{k:int}(object: ObjectOr0(k), id: Word):<> bool

(* Where the number of a message stands in the table, ~1 for one the table has no place for. *)
typedef ObjectPlace = [i:int | ~1 <= i; i < ALL_OBJECTS] int(i)

fun object_place(id: Word):<> ObjectPlace
fun object_row{i:nat | i < ALL_OBJECTS}(table: !ObjectTable, i: int(i)):<> ObjectRow

(* A new object of the program, or none when the table is full. *)
fun object_new{k:int}(table: !ObjectTable, face: Interface(k)):<!wrt> ObjectOr0(k)
(* Whether n more can be made. *)
fun object_room{n:nat}(table: !ObjectTable, n: int(n)):<> bool
(* A new object of the compositor under the number it gave; none when the table has no place for it: what
   comes for it is passed over. *)
fun object_given{k:int}(table: !ObjectTable, face: Interface(k), id: Word):<!wrt> ObjectOr0(k)
(* The number of one that was given, or none when the table does not have it. *)
fun object_known{k:int}(table: !ObjectTable, face: Interface(k), id: Word):<> ObjectOr0(k)
(* It is gone: its number waits for delete_id. Nothing happens for none. *)
fun object_gone{k:int}(table: !ObjectTable, object: ObjectOr0(k)):<!wrt> void
(* delete_id. *)
fun object_forgotten(table: !ObjectTable, id: Word):<!wrt> void

fun object_rank{k:int}(table: !ObjectTable, object: ObjectOr0(k)):<> FormRank
(* The greatest rank it is given stays. *)
fun object_ranked(table: !ObjectTable, id: Word, rank: FormRank):<!wrt> void
