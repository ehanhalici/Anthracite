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
    | 22 => BPDI()
    | _ => BL() (* loader rejects codes above property_domain_max; UCD default *)

implement bidi_class_code(kind) =
    case+ kind of
    | BL() => BIDI_CODE_L
    | BR() => BIDI_CODE_R
    | BAL() => BIDI_CODE_AL
    | BEN() => BIDI_CODE_EN
    | BES() => BIDI_CODE_ES
    | BET() => BIDI_CODE_ET
    | BAN() => BIDI_CODE_AN
    | BCS() => BIDI_CODE_CS
    | BB() => BIDI_CODE_B
    | BS() => BIDI_CODE_S
    | BWS() => BIDI_CODE_WS
    | BON() => BIDI_CODE_ON
    | BLRE() => BIDI_CODE_LRE
    | BLRO() => BIDI_CODE_LRO
    | BRLE() => BIDI_CODE_RLE
    | BRLO() => BIDI_CODE_RLO
    | BPDF() => BIDI_CODE_PDF
    | BNSM() => BIDI_CODE_NSM
    | BBN() => BIDI_CODE_BN
    | BFSI() => BIDI_CODE_FSI
    | BLRI() => BIDI_CODE_LRI
    | BRLI() => BIDI_CODE_RLI
    | BPDI() => BIDI_CODE_PDI

implement bidi_direction_of(code) =
    case+ code of
    | 0 => Some_vt(ForceLtr())
    | 1 => Some_vt(ForceRtl())
    | 2 => Some_vt(AutoLtr())
    | 3 => Some_vt(AutoRtl())
    | _ => None_vt()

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
