#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
#include "data_text/bidi/bidi_class_codes.hats"

implement bidi_class_of(code) =
    case+ code of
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
    | _ (* 22 *) => BPDI()

(* The class code of every class, in one place, as the byte the columns store. *)
implement bidi_class_byte(kind) =
    case+ kind of
    | BL() => '\000'
    | BR() => '\001'
    | BAL() => '\002'
    | BEN() => '\003'
    | BES() => '\004'
    | BET() => '\005'
    | BAN() => '\006'
    | BCS() => '\007'
    | BB() => '\010'
    | BS() => '\011'
    | BWS() => '\012'
    | BON() => '\013'
    | BLRE() => '\014'
    | BLRO() => '\015'
    | BRLE() => '\016'
    | BRLO() => '\017'
    | BPDF() => '\020'
    | BNSM() => '\021'
    | BBN() => '\022'
    | BFSI() => '\023'
    | BLRI() => '\024'
    | BRLI() => '\025'
    | BPDI() => '\026'

implement bidi_class_code(kind) = char2int1(bidi_class_byte(kind))

implement bidi_class_is_ltr(kind) = bidi_class_code(kind) = BIDI_CODE_L

implement bidi_class_is_strong(kind) = let
    val c = bidi_class_code(kind)
in
    c = BIDI_CODE_L orelse c = BIDI_CODE_R orelse c = BIDI_CODE_AL
end

implement bidi_class_is_isolate(kind) = let
    val c = bidi_class_code(kind)
in
    c = BIDI_CODE_FSI orelse c = BIDI_CODE_LRI orelse c = BIDI_CODE_RLI
end

implement bidi_class_is_pdi(kind) = bidi_class_code(kind) = BIDI_CODE_PDI

implement bidi_class_is_removed(kind) = let
    val c = bidi_class_code(kind)
in
    c = BIDI_CODE_LRE
        orelse c = BIDI_CODE_LRO
        orelse c = BIDI_CODE_RLE
        orelse c = BIDI_CODE_RLO
        orelse c = BIDI_CODE_PDF
        orelse c = BIDI_CODE_BN
end
