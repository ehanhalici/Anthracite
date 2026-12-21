#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
#include "data_text/line_break/line_class_codes.hats"

implement line_class_of(code) =
    case+ code of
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
    | _ (* ~1 *) => LMissing()

implement line_class_code(k) =
    case+ k of
    | LXX() => LINE_CODE_XX
    | LAI() => LINE_CODE_AI
    | LAK() => LINE_CODE_AK
    | LAL() => LINE_CODE_AL
    | LAP() => LINE_CODE_AP
    | LAS() => LINE_CODE_AS
    | LB2() => LINE_CODE_B2
    | LBA() => LINE_CODE_BA
    | LBB() => LINE_CODE_BB
    | LBK() => LINE_CODE_BK
    | LCB() => LINE_CODE_CB
    | LCJ() => LINE_CODE_CJ
    | LCL() => LINE_CODE_CL
    | LCM() => LINE_CODE_CM
    | LCP() => LINE_CODE_CP
    | LCR() => LINE_CODE_CR
    | LEB() => LINE_CODE_EB
    | LEM() => LINE_CODE_EM
    | LEX() => LINE_CODE_EX
    | LH2() => LINE_CODE_H2
    | LH3() => LINE_CODE_H3
    | LHH() => LINE_CODE_HH
    | LHL() => LINE_CODE_HL
    | LHY() => LINE_CODE_HY
    | LID() => LINE_CODE_ID
    | LIN() => LINE_CODE_IN
    | LIS() => LINE_CODE_IS
    | LJL() => LINE_CODE_JL
    | LJT() => LINE_CODE_JT
    | LJV() => LINE_CODE_JV
    | LLF() => LINE_CODE_LF
    | LNL() => LINE_CODE_NL
    | LNS() => LINE_CODE_NS
    | LNU() => LINE_CODE_NU
    | LOP() => LINE_CODE_OP
    | LPO() => LINE_CODE_PO
    | LPR() => LINE_CODE_PR
    | LQU() => LINE_CODE_QU
    | LRI() => LINE_CODE_RI
    | LSA() => LINE_CODE_SA
    | LSG() => LINE_CODE_SG
    | LSP() => LINE_CODE_SP
    | LSY() => LINE_CODE_SY
    | LVF() => LINE_CODE_VF
    | LVI() => LINE_CODE_VI
    | LWJ() => LINE_CODE_WJ
    | LZW() => LINE_CODE_ZW
    | LZWJ() => LINE_CODE_ZWJ
    | LGL() => LINE_CODE_GL
    | LMissing() => LINE_CODE_MISSING

implement line_break_code(d) =
    case+ d of
    | BreakForbidden() => 0
    | BreakOptional() => 1
    | BreakMandatory() => 2

(* LB31: a boundary that no earlier rule decided is a break opportunity. *)
implement line_finalize(d) =
    case+ d of
    | LineForbidden() => BreakForbidden()
    | LineOptional() => BreakOptional()
    | LineMandatory() => BreakMandatory()
    | LinePending() => BreakOptional()
