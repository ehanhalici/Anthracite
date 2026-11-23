#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"

fun has(flags: int, mask: int): bool = ieq(imod(idiv(flags,mask),2),1)
fun number(v: int): double = g0int2float_int_double(v)
fun f214(b: !Buf, p: int): double = number(sfnt_signed16(b,p)) / 16384.0

fun matrix_size(flags: int): int =
  if has(flags,8) then 2 else if has(flags,64) then 4 else if has(flags,128) then 8 else 0

fun matrix_flags_valid(flags: int): bool = let
  val count = iadd(iadd(if has(flags,8) then 1 else 0,if has(flags,64) then 1 else 0),
    if has(flags,128) then 1 else 0)
in ile(count,1) end

fun matrix_read(b: !Buf, p: int, flags: int): GlyphMatrix =
  if has(flags,8) then let val s = f214(b,p) in @{xx=s,xy=0.0,yx=0.0,yy=s} end
  else if has(flags,64) then @{xx=f214(b,p),xy=0.0,yx=0.0,yy=f214(b,iadd(p,2))}
  else if has(flags,128) then
    @{xx=f214(b,p),xy=f214(b,iadd(p,4)),yx=f214(b,iadd(p,2)),yy=f214(b,iadd(p,6))}
  else @{xx=1.0,xy=0.0,yx=0.0,yy=1.0}

(* Both arguments lie in the span checked by glyph_component_read: two bytes after the glyph index and flags (one
   big-endian pair read) or two words; no raw byte offset is needed. *)
fun component_arg(b: !Buf, at: int, second: bool, flags: int): int = let
  val pair = sfnt_be16(b,iadd(at,4))
  val value = if has(flags,1) then (if second then sfnt_be16(b,iadd(at,6)) else pair)
    else (if second then imod(pair,256) else idiv(pair,256))
  val modulus = if has(flags,1) then WORD16_MODULUS else 256
in if has(flags,2) andalso ige(value,idiv(modulus,2)) then isub(value,modulus) else value end

fun offset_mode_of(flags: int): ComponentOffset =
  if has(flags,2048) andalso not(has(flags,4096)) then ScaledOffset() else UnscaledOffset()

fun placement_of(flags: int, arg1: int, arg2: int): ComponentPlacement =
  @{points=not(has(flags,2)),first=arg1,second=arg2,mode=offset_mode_of(flags)}

fun component_record(b: !Buf, span: SfntSpan, offset: int, flags: int): GlyphComponent = let
  val at = iadd(span.offset,offset)
  val step = if has(flags,1) then 2 else 1
  val q = iadd(at,iadd(4,imul(step,2)))
  val a = component_arg(b,at,false,flags)
  val c = component_arg(b,at,true,flags)
in @{glyph=sfnt_be16(b,iadd(at,2)),placement=placement_of(flags,a,c),matrix=matrix_read(b,q,flags),
  next=iadd(offset,iadd(4,iadd(imul(step,2),matrix_size(flags)))),more=has(flags,32),
  use_metrics=has(flags,512),round_grid=has(flags,4),instructions=has(flags,256)} end

implement glyph_component_read(b,span,p,glyphs) =
  if not(sfnt_contains(span,p,4)) then InvalidComponent() else let
    val at = iadd(span.offset,p)
    val flags = sfnt_be16(b,at)
    val bytes = iadd(4,iadd(if has(flags,1) then 4 else 2,matrix_size(flags)))
  in if not(matrix_flags_valid(flags)) orelse not(sfnt_contains(span,p,bytes))
      orelse ilt(sfnt_be16(b,at),0) orelse ilt(sfnt_be16(b,iadd(at,2)),0)
      orelse ige(sfnt_be16(b,iadd(at,2)),glyphs) then InvalidComponent()
    else ParsedComponent(component_record(b,span,p,flags)) end

implement glyph_identity() = @{matrix= @{xx=1.0,xy=0.0,yx=0.0,yy=1.0},dx=0.0,dy=0.0}
implement glyph_matrix_point(m,x,y) = @(m.xx*x + m.xy*y,m.yx*x + m.yy*y)

fun matrix_product(a: GlyphMatrix, b: GlyphMatrix): GlyphMatrix =
  @{xx=a.xx*b.xx + a.xy*b.yx,xy=a.xx*b.xy + a.xy*b.yy,
    yx=a.yx*b.xx + a.yy*b.yx,yy=a.yx*b.xy + a.yy*b.yy}

fun component_offset(child: GlyphComponent): @(double,double) = let val p=child.placement
in if p.points then @(0.0,0.0) else case+ p.mode of
    | UnscaledOffset() => @(number(p.first),number(p.second))
    | ScaledOffset() => glyph_matrix_point(child.matrix,number(p.first),number(p.second)) end

implement glyph_component_transform(parent,child) = let
  val @(x,y) = component_offset(child)
  val @(dx,dy) = glyph_matrix_point(parent.matrix,x,y)
in @{matrix=matrix_product(parent.matrix,child.matrix),dx=parent.dx+dx,dy=parent.dy+dy} end
