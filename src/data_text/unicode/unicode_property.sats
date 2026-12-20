staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "mem.sats"
staload "foundation/arith.sats"

datatype PropertyDomain(int) =
    | WordProperty(1)
    | BidiProperty(2)
    | JoiningProperty(3)
    | LineProperty(4)
    | EastAsianProperty(5)
    | CategoryProperty(6)
    | ScriptProperty(7)
    | IgnorableProperty(8)
    | ModifierMarkProperty(9)

typedef AnyPropertyDomain = [kind:int] PropertyDomain(kind)

datatype PropertyFailure =
      PropertyIo
    | PropertyHeader
    | PropertyRanges

typedef PropertyError = @{
    failure = PropertyFailure,
    (* the door's reason: the reader's for a read error, IngressMalformed for a bad table *)
    cause = IngressError
}

#include "foundation/units.hats"

(* The loaded table, parsed once (property_parse): n ranges, sorted and contiguous from 0, each with
   its first and last scalar (below UNICODE_SCALAR_LIMIT) and its value (a natural number at most the
   domain's property_domain_max), and the value of every scalar below UNICODE_DENSE_SCALARS. The
   ranges are in the element types, so a lookup reads them back with no check. *)
typedef PropertyScalar = [s:nat | s < 1114112] int(s)
typedef PropertyStored = [v:nat] int(v)

datavtype PropertyMap(int) =
    {kind:int}{n:pos | n <= SZ_MAX}{lf,ll,lv,ld:addr} PropertyMap(kind) of (
        arrayptr(PropertyScalar, lf, n),
        arrayptr(PropertyScalar, ll, n),
        arrayptr(PropertyStored, lv, n),
        arrayptr(PropertyStored, ld, UNICODE_DENSE_SCALARS),
        int(n)
    )

datavtype PropertyLoad(int) =
    | {kind:int} PropertyLoaded(kind) of PropertyMap(kind)
    | {kind:int} PropertyRejected(kind) of PropertyError

macdef PROPERTY_MAGIC = 1096110160
macdef PROPERTY_VERSION = 180000
macdef UNICODE_SCALAR_LIMIT = 1114112

(* The domain's own index: the serialized code of the table. *)
fun property_domain_code{kind:int}(domain: PropertyDomain(kind)):<> int(kind)
(* The largest value a table of this domain may hold. *)
fun property_domain_max{kind:int}(domain: PropertyDomain(kind)):<> [m:nat] int(m)
(* A value of the domain: 0..property_domain_max, and for scripts four letters (an ISO 15924 tag,
   uppercase first). *)
fun property_serialized_value_valid{kind:int}{v:int}(
    domain: PropertyDomain(kind),
    value: int(v)
):<> bool
fun property_load{kind:int}(
    input: TextFileResult,
    domain: PropertyDomain(kind)
):<1> PropertyLoad(kind)
fun property_parse{kind:int}(bytes: Buf, domain: PropertyDomain(kind)):<1> PropertyLoad(kind)
(* The stored value of cp (0 for a scalar in no range). *)
fun property_value{kind:int}(map: !PropertyMap(kind), cp: int):<1> PropertyStored
(* Contract check: dense entries equal the binary search for every dense scalar. *)
fun property_dense_match{kind:int}(map: !PropertyMap(kind)):<1> bool
fun property_dispose{kind:int}(map: PropertyMap(kind)):<1> void
