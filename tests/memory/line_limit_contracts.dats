#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "data_ast/document/line_limit.sats"
staload _ = "data_ast/document/line_limit.dats"

(* The counts at the edge of a line table (data_ast/document/line_limit.sats), asked without a table of
   that size: a document of more lines is refused where its table is built and where an edit adds to
   it, and both ask this. *)

fn wrong(name: string, got: bool, want: bool): natLte(1) =
    if got = want then
        0
    else let
        val () = println!("event=line_limit_contract status=failed case=", name, " got=", got)
    in
        1
    end

implement main0() =
    println!(
        "event=line_limit_contracts errors=",
        wrong("none", line_count_fits(0), true)
            + wrong("the_most", line_count_fits(268435455), true)
            + wrong("one_more", line_count_fits(268435456), false)
            + wrong("largest_int", line_count_fits(2147483647), false)
    )
