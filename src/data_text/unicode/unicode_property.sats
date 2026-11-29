staload "data_text/source/text_source.sats"
staload "mem.sats"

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
    code = int
}

#include "foundation/units.hats"

(* Parsed table: header (4 words), n ranges (3 words each), then the dense
   array of UNICODE_DENSE_SCALARS values. The capacity index c covers all of
   it, so every lookup reads at a proven word offset (no run-time check). *)
datavtype PropertyMap(int) =
    {kind:int}{c,n:nat | 16 + 12 * n + 4 * UNICODE_DENSE_SCALARS <= c} PropertyMap(kind) of (
        BufN(c),
        int(n)
    )

datavtype PropertyLoad(int) =
    | {kind:int} PropertyLoaded(kind) of PropertyMap(kind)
    | {kind:int} PropertyRejected(kind) of PropertyError

macdef PROPERTY_MAGIC = 1096110160
macdef PROPERTY_VERSION = 180000
macdef UNICODE_SCALAR_LIMIT = 1114112

(* The domain's own index: the serialized code of the table. *)
fun property_domain_code{kind:int}(domain: PropertyDomain(kind)): int(kind)
(* The largest value a table of this domain may hold. *)
fun property_domain_max{kind:int}(domain: PropertyDomain(kind)): [m:nat] int(m)
fun property_serialized_value_valid{kind:int}(domain: PropertyDomain(kind), value: int): bool
fun property_load{kind:int}(input: TextFileResult, domain: PropertyDomain(kind)): PropertyLoad(kind)
fun property_parse{kind:int}(bytes: Buf, domain: PropertyDomain(kind)): PropertyLoad(kind)
(* The stored value of cp (0 for a scalar in no range); a negative stored word is logged and read as 0,
   the loader having rejected it. *)
fun property_value{kind:int}(map: !PropertyMap(kind), cp: int): [v:nat] int(v)
(* Contract check: dense entries equal the binary search for every dense scalar. *)
fun property_dense_match{kind:int}(map: !PropertyMap(kind)): bool
fun property_dispose{kind:int}(map: PropertyMap(kind)): void
