(* Private capability contract: the arithmetic, storage and conditional operators of a Type 2
   charstring (the two-byte ones that draw nothing). *)
staload "data_font/resources/font.sats"

typedef CffSp = [s:nat | s <= 48] int(s)

(* How a charstring stands: it runs, or it is over because the glyph is drawn or refused. *)
datatype CffStage(bool) =
    | CffRunning(true)
    | CffDrawn(false)
    | CffOverBudget(false)
    | CffOperandRefused(false)
    | CffOperatorRefused(false)

typedef CffOperated = @{
    stage = [r:bool] CffStage(r),
    sp = CffSp
}

(* The words get reads before a put are 0: made so once for a glyph. *)
fun cff_transient_clear(f: !Font):<1> void

(* The operator 12 op over the sp values of the stack, as FreeType 2.14.3 runs it
   (psaux/psintrp.c). Too few operands, a dup of a full stack and a roll of more values than there
   are refuse the glyph, and so does an index that is no whole number. random is refused: what
   FreeType draws with it changes from one load of the face to the next. An operator that Type 2
   reserves or gave up (dotsection) clears the stack. *)
fun cff_operate{o,s:nat | s <= 48}(f: !Font, operator: int(o), sp: int(s)):<1> CffOperated
