#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "foundation/arith.sats"
staload "search/ix_store.sats"
staload "data_ast/document/doc.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"

datatype SearchScope =
      ScopeVault
    | ScopeDoc

(* The indexed search reads no note itself: the files the index admits are visited in
   catalog order; one open in a tab is matched in its text, any other is asked for
   (NeedNote) and matched from the answer. The run holds the parsed query (its term pool, its
   n terms of 16 bytes each inside the term table, n <= MAX_QUERY_TERMS) and the next file. *)
datavtype IxMatchRun =
    {pc,tc,n,f:nat |
        16 * n <= tc;
        n <= 8;
        pc <= SZ_MAX;
        tc <= SZ_MAX;
        f <= SZ_MAX
    } IxMatchRunOf of (BufN(pc), BufN(tc), int(n), int(f))

datavtype IxMatch =
    | IxMatchDone of (IxMatchRun)
    | IxMatchAsk of (Need(nk_note), IxMatchRun)

fun ix_match_start(q: !Buf): IxMatchRun
fun ix_match_next(
    run: IxMatchRun,
    tabs: !Tabs,
    ixf: !IxFiles,
    ixp: !Buf,
    ixb: &Buf >> _,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _,
    nfiles_hit: &int >> _,
    is_partial: &int >> _
): IxMatch
(* The answer for the file the run stopped at: matched, the run moves past it. *)
fun ix_match_answer(
    run: IxMatchRun,
    a: Answer(nk_note),
    ixf: !IxFiles,
    ixp: !Buf,
    hits: &Buf >> _,
    hmeta: &Buf >> _,
    hjump: &Buf >> _,
    hn: &int >> _,
    nfiles_hit: &int >> _
): IxMatchRun
fun ix_match_free(run: IxMatchRun): void

(* The document position of the first match of q from from_pos (dir > 0 forwards,
   otherwise backwards), or ~1 when there is none. *)
fun ix_doc_find{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    q: !Buf,
    from_pos: int,
    dir: int
): [r:int | r >= ~1] int(r)
fun doc_reveal{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: int): void
