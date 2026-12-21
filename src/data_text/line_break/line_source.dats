#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_source.sats"
staload "data_text/line_break/line_predicates.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/utf8/utf8.sats"

(* Raw property codes are decoded here, once, at the data boundary. *)
fn east_of(code: PropertyValue(5)):<> bool =
    case+ code of
    | 3 => true
    | 4 => true
    | 5 => true
    | _ => false

fn facts_of(width: PropertyValue(5), gc: PropertyValue(6), ep: bool):<> LineFacts =
    @{east = east_of(width), initial = gc = 16, final = gc = 17, potential = gc = 0 andalso ep}

fn resolved(k: LineClass, gc: PropertyValue(6)):<> LineClass =
    case+ k of
    | LXX() => LAL()
    | LAI() => LAL()
    | LSG() => LAL()
    | LCJ() => LNS()
    | LSA() => if gc = 6 orelse gc = 7 then LCM() else LAL()
    | LAK() => k
    | LAL() => k
    | LAP() => k
    | LAS() => k
    | LB2() => k
    | LBA() => k
    | LBB() => k
    | LBK() => k
    | LCB() => k
    | LCL() => k
    | LCM() => k
    | LCP() => k
    | LCR() => k
    | LEB() => k
    | LEM() => k
    | LEX() => k
    | LH2() => k
    | LH3() => k
    | LHH() => k
    | LHL() => k
    | LHY() => k
    | LID() => k
    | LIN() => k
    | LIS() => k
    | LJL() => k
    | LJT() => k
    | LJV() => k
    | LLF() => k
    | LNL() => k
    | LNS() => k
    | LNU() => k
    | LOP() => k
    | LPO() => k
    | LPR() => k
    | LQU() => k
    | LRI() => k
    | LSP() => k
    | LSY() => k
    | LVF() => k
    | LVI() => k
    | LWJ() => k
    | LZW() => k
    | LZWJ() => k
    | LGL() => k
    | LMissing() => k

implement line_source_token(map, width, category, emoji, cp) = let
    val kind = line_class_of(property_value_of(map, cp))
    val gc = property_value_of(category, cp)
    val facts = facts_of(property_value_of(width, cp), gc, unicode_pictographic(emoji, cp))
in
    @{kind = resolved(kind, gc), cp = cp, facts = facts, zwj = line_is_zwj(kind)}
end

(* LB10's virtual A resets every property, not just Line_Break. *)
implement line_unbound_mark(t) =
    @{
        kind = LAL(),
        cp = 65,
        facts = @{east = false, initial = false, final = false, potential = false},
        zwj = t.zwj
    }
