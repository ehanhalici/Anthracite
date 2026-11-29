#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_work.sats"

(* A running maximum of component counts, always a natural number: each rule's u16 count
   replaces it only when strictly larger. *)
fun grown{m:nat}{v:nat}(maximum: int(m), value: int(v)): [r:nat] int(r) =
    if value > maximum then value else maximum

fun rules{nb,n:nat}{m:nat} .<n>. (
    left: int(n),
    b: !BufN(nb),
    s: OtSpan,
    i: int,
    maximum: int(m)
): [r:nat] int(r) =
    if left = 0 then
        maximum
    else let
        val child = gsub_ligature_rule_in(b, s, i)
    in
        rules(left - 1, b, s, iadd(i, 1), grown(maximum, gsub_ligature_rule_size_in(b, child)))
    end

fun sets{nb,n,im:nat | im <= nb}{m:nat} .<n>. (
    left: int(n),
    b: !BufN(nb),
    info: GsubLigatureInfoOf(im),
    i: int,
    maximum: int(m)
): [r:nat] int(r) =
    if left = 0 then
        maximum
    else let
        val child = gsub_ligature_set_in(b, info, i)
        val count = gsub_ligature_set_count_in(b, child)
    in
        sets(left - 1, b, info, iadd(i, 1), rules(count, b, child.span, 0, maximum))
    end

implement gsub_ligature_maximum_in{n,m}(b, info) =
    case+ nat_ix(info.count) of
    | ~Some_vt(n) => sets(n, b, info, 0, 0)
    | ~None_vt() => let
            val () = println!("event=ligature_maximum status=rejected reason=negative_count")
        in
            0
        end
