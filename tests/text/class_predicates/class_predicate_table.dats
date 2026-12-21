#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_predicates.sats"
staload "data_text/word_break/word_types.sats"
staload "data_text/word_break/word_predicates.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_predicates.sats"

(* Every class predicate against a reference truth table.  The tables below were generated
   from the per-class `case` predicates that the class-code comparisons replaced: for each
   constructor of each class datatype, the list of predicates (by index) that were true.
   `*_expect` is an exhaustive `case+` over the datatype, so a new constructor cannot be
   added without extending the table.  `*_ctor_at` lists the constructors in code order,
   `*_table` checks the code of each and all predicates for each, `*_inverse` checks that
   the code mapper and its inverse agree. *)

fun miss(ok: bool): [x:nat | x <= 1] int(x) = if ok then 0 else 1

fun line_pred_at(k: LineClass, i: int): bool =
    case+ i of
    | 0 => line_is_al(k)
    | 1 => line_is_hl(k)
    | 2 => line_is_bk(k)
    | 3 => line_is_cm(k)
    | 4 => line_is_cr(k)
    | 5 => line_is_lf(k)
    | 6 => line_is_missing(k)
    | 7 => line_is_nl(k)
    | 8 => line_is_zwj(k)
    | 9 => line_is_id(k)
    | 10 => line_is_eb(k)
    | 11 => line_is_em(k)
    | 12 => line_is_ri(k)
    | 13 => line_is_ba(k)
    | 14 => line_is_bb(k)
    | 15 => line_is_hh(k)
    | 16 => line_is_hy(k)
    | 17 => line_is_nu(k)
    | 18 => line_is_po(k)
    | 19 => line_is_pr(k)
    | 20 => line_is_b2(k)
    | 21 => line_is_cl(k)
    | 22 => line_is_cp(k)
    | 23 => line_is_ex(k)
    | 24 => line_is_in(k)
    | 25 => line_is_is(k)
    | 26 => line_is_ns(k)
    | 27 => line_is_op(k)
    | 28 => line_is_qu(k)
    | 29 => line_is_sy(k)
    | 30 => line_is_xx(k)
    | 31 => line_is_ai(k)
    | 32 => line_is_cj(k)
    | 33 => line_is_sa(k)
    | 34 => line_is_sg(k)
    | 35 => line_is_cb(k)
    | 36 => line_is_gl(k)
    | 37 => line_is_sp(k)
    | 38 => line_is_wj(k)
    | 39 => line_is_zw(k)
    | 40 => line_is_ak(k)
    | 41 => line_is_ap(k)
    | 42 => line_is_as(k)
    | 43 => line_is_h2(k)
    | 44 => line_is_h3(k)
    | 45 => line_is_jl(k)
    | 46 => line_is_jt(k)
    | 47 => line_is_jv(k)
    | 48 => line_is_vf(k)
    | 49 => line_is_vi(k)
    | _ => false

fun line_ctor_at(i: int): LineClass =
    case+ i of
    | 0 => LXX()
    | 1 => LAI()
    | 2 => LAK()
    | 3 => LAL()
    | 4 => LAP()
    | 5 => LAS()
    | 6 => LB2()
    | 7 => LBA()
    | 8 => LBB()
    | 9 => LBK()
    | 10 => LCB()
    | 11 => LCJ()
    | 12 => LCL()
    | 13 => LCM()
    | 14 => LCP()
    | 15 => LCR()
    | 16 => LEB()
    | 17 => LEM()
    | 18 => LEX()
    | 19 => LH2()
    | 20 => LH3()
    | 21 => LHH()
    | 22 => LHL()
    | 23 => LHY()
    | 24 => LID()
    | 25 => LIN()
    | 26 => LIS()
    | 27 => LJL()
    | 28 => LJT()
    | 29 => LJV()
    | 30 => LLF()
    | 31 => LNL()
    | 32 => LNS()
    | 33 => LNU()
    | 34 => LOP()
    | 35 => LPO()
    | 36 => LPR()
    | 37 => LQU()
    | 38 => LRI()
    | 39 => LSA()
    | 40 => LSG()
    | 41 => LSP()
    | 42 => LSY()
    | 43 => LVF()
    | 44 => LVI()
    | 45 => LWJ()
    | 46 => LZW()
    | 47 => LZWJ()
    | 48 => LGL()
    | _ => LMissing()

fun line_expect(k: LineClass, i: int): bool =
    case+ k of
    | LXX() => i = 30
    | LAI() => i = 31
    | LAK() => i = 40
    | LAL() => i = 0
    | LAP() => i = 41
    | LAS() => i = 42
    | LB2() => i = 20
    | LBA() => i = 13
    | LBB() => i = 14
    | LBK() => i = 2
    | LCB() => i = 35
    | LCJ() => i = 32
    | LCL() => i = 21
    | LCM() => i = 3
    | LCP() => i = 22
    | LCR() => i = 4
    | LEB() => i = 10
    | LEM() => i = 11
    | LEX() => i = 23
    | LH2() => i = 43
    | LH3() => i = 44
    | LHH() => i = 15
    | LHL() => i = 1
    | LHY() => i = 16
    | LID() => i = 9
    | LIN() => i = 24
    | LIS() => i = 25
    | LJL() => i = 45
    | LJT() => i = 46
    | LJV() => i = 47
    | LLF() => i = 5
    | LNL() => i = 7
    | LNS() => i = 26
    | LNU() => i = 17
    | LOP() => i = 27
    | LPO() => i = 18
    | LPR() => i = 19
    | LQU() => i = 28
    | LRI() => i = 12
    | LSA() => i = 33
    | LSG() => i = 34
    | LSP() => i = 37
    | LSY() => i = 29
    | LVF() => i = 48
    | LVI() => i = 49
    | LWJ() => i = 38
    | LZW() => i = 39
    | LZWJ() => i = 8
    | LGL() => i = 36
    | LMissing() => i = 6

fun line_row{p:nat}{a:nat} .<p>. (p: int(p), k: LineClass, acc: int(a)): [n:nat] int(n) =
    if p = 0 then
        acc
    else let
        val i = p - 1
        val bad = miss(line_pred_at(k, i) = line_expect(k, i))
    in
        line_row(p - 1, k, acc + bad)
    end

fun line_want{i:int}(i: int(i)): [w:int] int(w) = if i < 49 then i else ~1

fun line_table{c:nat}{a:nat} .<c>. (c: int(c), acc: int(a)): [n:nat] int(n) =
    if c = 0 then
        acc
    else let
        val i = c - 1
        val k = line_ctor_at(i)
        val want = line_want(i)
        val bad = miss(line_class_code(k) = want)
    in
        line_table(c - 1, line_row(50, k, acc + bad))
    end

fun line_inverse{c:nat | c <= 49}{a:nat} .<c>. (c: int(c), acc: int(a)): [n:nat] int(n) =
    if c = 0 then
        acc
    else let
        val i = c - 1
        val bad = miss(line_class_code(line_class_of(i)) = i)
    in
        line_inverse(c - 1, acc + bad)
    end

fun word_pred_at(k: WordKind, i: int): bool =
    case+ i of
    | 0 => word_is_missing(k)
    | 1 => word_is_cr(k)
    | 2 => word_is_lf(k)
    | 3 => word_is_newline(k)
    | 4 => word_is_ignored(k)
    | 5 => word_is_zwj(k)
    | 6 => word_is_space(k)
    | 7 => word_is_letter(k)
    | 8 => word_is_hebrew(k)
    | 9 => word_is_numeric(k)
    | 10 => word_is_katakana(k)
    | 11 => word_is_extendnum(k)
    | 12 => word_is_extensible(k)
    | 13 => word_is_regional(k)
    | 14 => word_is_single(k)
    | 15 => word_is_double(k)
    | 16 => word_is_letter_bridge(k)
    | 17 => word_is_number_bridge(k)
    | 18 => word_needs_future(k)
    | _ => false

fun word_ctor_at(i: int): WordKind =
    case+ i of
    | 0 => WOther()
    | 1 => WCR()
    | 2 => WLF()
    | 3 => WNewline()
    | 4 => WExtend()
    | 5 => WZWJ()
    | 6 => WRegional()
    | 7 => WFormat()
    | 8 => WKatakana()
    | 9 => WHebrew()
    | 10 => WLetter()
    | 11 => WSingle()
    | 12 => WDouble()
    | 13 => WMidNumLet()
    | 14 => WMidLetter()
    | 15 => WMidNum()
    | 16 => WNumeric()
    | 17 => WExtendNum()
    | 18 => WSpace()
    | _ => WMissing()

fun word_expect(k: WordKind, i: int): bool =
    case+ k of
    | WOther() => false
    | WCR() => i = 1 orelse i = 3
    | WLF() => i = 2 orelse i = 3
    | WNewline() => i = 3
    | WExtend() => i = 4
    | WZWJ() => i = 4 orelse i = 5
    | WRegional() => i = 13
    | WFormat() => i = 4
    | WKatakana() => i = 10 orelse i = 12
    | WHebrew() => i = 7 orelse i = 8 orelse i = 12
    | WLetter() => i = 7 orelse i = 12
    | WSingle() => i = 14 orelse i = 16 orelse i = 17 orelse i = 18
    | WDouble() => i = 15 orelse i = 18
    | WMidNumLet() => i = 16 orelse i = 17 orelse i = 18
    | WMidLetter() => i = 16 orelse i = 18
    | WMidNum() => i = 17 orelse i = 18
    | WNumeric() => i = 9 orelse i = 12
    | WExtendNum() => i = 11 orelse i = 12
    | WSpace() => i = 6
    | WMissing() => i = 0

fun word_row{p:nat}{a:nat} .<p>. (p: int(p), k: WordKind, acc: int(a)): [n:nat] int(n) =
    if p = 0 then
        acc
    else let
        val i = p - 1
        val bad = miss(word_pred_at(k, i) = word_expect(k, i))
    in
        word_row(p - 1, k, acc + bad)
    end

fun word_want{i:int}(i: int(i)): [w:int] int(w) = if i < 19 then i else ~1

fun word_table{c:nat}{a:nat} .<c>. (c: int(c), acc: int(a)): [n:nat] int(n) =
    if c = 0 then
        acc
    else let
        val i = c - 1
        val k = word_ctor_at(i)
        val want = word_want(i)
        val bad = miss(word_kind_code(k) = want)
    in
        word_table(c - 1, word_row(19, k, acc + bad))
    end

fun bidi_pred_at(k: BidiClass, i: int): bool =
    case+ i of
    | 0 => bidi_is_nsm(k)
    | 1 => bidi_is_arabic(k)
    | 2 => bidi_is_en(k)
    | 3 => bidi_is_an(k)
    | 4 => bidi_is_et(k)
    | 5 => bidi_is_separator(k)
    | 6 => bidi_is_cs(k)
    | 7 => bidi_is_neutral(k)
    | 8 => bidi_is_other(k)
    | 9 => bidi_is_line_separator(k)
    | 10 => bidi_is_line_space(k)
    | 11 => bidi_is_paragraph_separator(k)
    | 12 => bidi_class_is_ltr(k)
    | 13 => bidi_class_is_strong(k)
    | 14 => bidi_class_is_isolate(k)
    | 15 => bidi_class_is_pdi(k)
    | 16 => bidi_class_is_removed(k)
    | _ => false

fun bidi_ctor_at(i: int): BidiClass =
    case+ i of
    | 0 => BL()
    | 1 => BR()
    | 2 => BAL()
    | 3 => BEN()
    | 4 => BES()
    | 5 => BET()
    | 6 => BAN()
    | 7 => BCS()
    | 8 => BB()
    | 9 => BS()
    | 10 => BWS()
    | 11 => BON()
    | 12 => BLRE()
    | 13 => BLRO()
    | 14 => BRLE()
    | 15 => BRLO()
    | 16 => BPDF()
    | 17 => BNSM()
    | 18 => BBN()
    | 19 => BFSI()
    | 20 => BLRI()
    | 21 => BRLI()
    | 22 => BPDI()
    | _ => BPDI()

fun bidi_expect(k: BidiClass, i: int): bool =
    case+ k of
    | BL() => i = 12 orelse i = 13
    | BR() => i = 13
    | BAL() => i = 1 orelse i = 13
    | BEN() => i = 2
    | BES() => i = 5
    | BET() => i = 4
    | BAN() => i = 3
    | BCS() => i = 5 orelse i = 6
    | BB() => i = 7 orelse i = 9 orelse i = 11
    | BS() => i = 7 orelse i = 9
    | BWS() => i = 7 orelse i = 10
    | BON() => i = 7 orelse i = 8
    | BLRE() => i = 16
    | BLRO() => i = 16
    | BRLE() => i = 16
    | BRLO() => i = 16
    | BPDF() => i = 16
    | BNSM() => i = 0
    | BBN() => i = 16
    | BFSI() => i = 7 orelse i = 10 orelse i = 14
    | BLRI() => i = 7 orelse i = 10 orelse i = 14
    | BRLI() => i = 7 orelse i = 10 orelse i = 14
    | BPDI() => i = 7 orelse i = 10 orelse i = 15

fun bidi_row{p:nat}{a:nat} .<p>. (p: int(p), k: BidiClass, acc: int(a)): [n:nat] int(n) =
    if p = 0 then
        acc
    else let
        val i = p - 1
        val bad = miss(bidi_pred_at(k, i) = bidi_expect(k, i))
    in
        bidi_row(p - 1, k, acc + bad)
    end

fun bidi_want{i:int}(i: int(i)): [w:int] int(w) = i

fun bidi_table{c:nat}{a:nat} .<c>. (c: int(c), acc: int(a)): [n:nat] int(n) =
    if c = 0 then
        acc
    else let
        val i = c - 1
        val k = bidi_ctor_at(i)
        val want = bidi_want(i)
        val bad = miss(bidi_class_code(k) = want)
    in
        bidi_table(c - 1, bidi_row(17, k, acc + bad))
    end

fun bidi_inverse{c:nat | c <= 23}{a:nat} .<c>. (c: int(c), acc: int(a)): [n:nat] int(n) =
    if c = 0 then
        acc
    else let
        val i = c - 1
        val bad = miss(bidi_class_code(bidi_class_of(i)) = i)
    in
        bidi_inverse(c - 1, acc + bad)
    end

fun report(name: string, errors: Nat): [n:nat] int(n) = let
    val () = println!("event=class_predicate_table table=", name, " errors=", errors)
in
    errors
end

implement main0() = let
    val errors =
        report("line", line_table(50, 0) + line_inverse(49, 0))
            + report("word", word_table(20, 0))
            + report("bidi", bidi_table(23, 0) + bidi_inverse(23, 0))
in
    if errors > 0 then exit(1) else ()
end
