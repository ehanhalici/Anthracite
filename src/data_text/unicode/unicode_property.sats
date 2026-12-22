staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"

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

(* The values of a domain, by its serialized code: a class code of the domain's table, a script's
   ISO 15924 tag (four letters, checked at load), or a flag. PROPERTY_VALUE is the bound of
   property_domain_max as a static fact: the readers of a value (word_kind_of,
   bidi_class_of, line_class_of ...) take a code
   of their own domain, so they have no arm for a code no table holds. *)
stadef PROPERTY_VALUE(kind:int,v:int) =
    (kind == 1 && v <= 18)
        || (kind == 2 && v <= 22)
        || (kind == 3 && v <= 5)
        || (kind == 4 && v <= 48)
        || (kind == 5 && v <= 5)
        || (kind == 6 && v <= 29)
        || kind == 7
        || (kind == 8 && v <= 1)
        || (kind == 9 && v <= 1)

typedef PropertyValue(kind:int) = [v:nat | PROPERTY_VALUE(kind,v)] int(v)

(* The loaded table, parsed once (property_parse): n ranges, sorted and contiguous from 0, each with
   its first and last scalar and its value (at most m, itself a value of the domain),
   and the value of every
   scalar below UNICODE_DENSE_SCALARS. The ranges are in the element types, so a lookup reads them
   back with no check. *)
datavtype PropertyMap(int) =
    {kind:int}{m:nat | PROPERTY_VALUE(kind,m)}{n:pos |
        n <= SZ_MAX
    }{lf,ll,lv,ld:addr} PropertyMap(kind) of (
        arrayptr(UnicodeScalar, lf, n),
        arrayptr(UnicodeScalar, ll, n),
        arrayptr(natLte(m), lv, n),
        arrayptr(natLte(m), ld, UNICODE_DENSE_SCALARS),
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
fun property_domain_max{kind:int}(
    domain: PropertyDomain(kind)
):<> [m:nat | PROPERTY_VALUE(kind,m)] int(m)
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
(* The value of a scalar. *)
fun property_value_of{kind:int}(map: !PropertyMap(kind), cp: UnicodeScalar):<1> PropertyValue(kind)
(* The same for a number the caller cannot prove a scalar (a glyph record keeps a plain natural): 0,
   the value of an unlisted scalar, for a number outside the code space. *)
fun property_value{kind:int}(map: !PropertyMap(kind), cp: Nat):<1> PropertyValue(kind)
(* Contract check: dense entries equal the binary search for every dense scalar. *)
fun property_dense_match{kind:int}(map: !PropertyMap(kind)):<1> bool
fun property_dispose{kind:int}(map: PropertyMap(kind)):<1> void
