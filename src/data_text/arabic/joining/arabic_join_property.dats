#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_text/arabic/joining/arabic_join.sats"

implement arabic_joining_of(code) =
    case+ code of
    | 0 => JoinNone()
    | 1 => JoinRight()
    | 2 => JoinLeft()
    | 3 => JoinDual()
    | 4 => JoinCausing()
    | 5 => JoinTransparent()
    | _ => JoinNone() (* loader rejects codes above property_domain_max; UCD default *)

implement arabic_joining(map, scalar) = arabic_joining_of(property_value(map, scalar))

implement arabic_boundary_next(joining, current) =
    case+ joining of
    | JoinNone() => BoundaryNone()
    | JoinRight() => BoundaryRight()
    | JoinLeft() => BoundaryLeft()
    | JoinDual() => BoundaryDual()
    | JoinCausing() => BoundaryCausing()
    | JoinTransparent() => current
