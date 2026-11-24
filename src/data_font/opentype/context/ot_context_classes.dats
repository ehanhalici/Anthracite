#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/context/ot_context_header.sats"
fun read_class{n,o,l:nat | o + l <= n}(b: !BufN(n),sp: OtSpanAt(o,l),info: OtContextInfo,field: int): OtClassRead = let
  val w=ot_u16_row(b,sp,field)
  val child=ot_child_dyn{n,o,l}(sp,w.value,info.floor)
in if not(w.ok) then ClassRejected(ot_error(OtBounds(),sp)) else case+ child.kind of
  | ChildMissing() => ClassRejected(ot_error(OtBounds(),sp))
  | ChildInvalid() => ClassRejected(ot_error(OtBounds(),sp))
  | ChildPresent() => ot_classdef_parse_n(b,child.span,info.glyphs) end
fun with_input(info: OtContextInfo,c: OtClassInfo): OtContextInfo = let
  var output: OtContextInfo=info val ()=output.inputClass := c in output end
fun with_back(info: OtContextInfo,c: OtClassInfo): OtContextInfo = let
  var output: OtContextInfo=info val ()=output.backClass := c in output end
fun with_look(info: OtContextInfo,c: OtClassInfo): OtContextInfo = let
  var output: OtContextInfo=info val ()=output.lookClass := c in output end
fun look{n,o,l:nat | o + l <= n}(b: !BufN(n),sp: OtSpanAt(o,l),info: OtContextInfo): OtContextHeaderRead = case+ read_class(b,sp,info,8) of
  | ~ClassRejected(e) => ContextHeaderRejected(e)
  | ~ClassAccepted(c) => ContextHeaderAccepted(with_look(info,c))
fun back{n,o,l:nat | o + l <= n}(b: !BufN(n),sp: OtSpanAt(o,l),info: OtContextInfo): OtContextHeaderRead = case+ read_class(b,sp,info,4) of
  | ~ClassRejected(e) => ContextHeaderRejected(e) | ~ClassAccepted(c) => look(b,sp,with_back(info,c))
fun input_field(mode: OtContextMode): int = case+ mode of | ContextPlain() => 4 | ContextChained() => 6
implement ot_context_classes{n,o,l}(b,sp,info) = case+ read_class(b,sp,info,input_field(info.mode)) of
  | ~ClassRejected(e) => ContextHeaderRejected(e) | ~ClassAccepted(c) => let val out=with_input(info,c) in
    case+ info.mode of
    | ContextPlain() => ContextHeaderAccepted(out) | ContextChained() => back(b,sp,out) end
