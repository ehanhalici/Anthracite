#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "data_ast/document/doc.sats"
staload "search/ix_store.sats"
staload "effect/need.sats"

fun ix_extract_doc{nD1,tD1,fi:nat}(
    d: !DocOf(nD1, tD1),
    fid: int(fi),
    ixs: &Buf >> _,
    ixp: &Buf >> _,
    ixb: &Buf >> _
): void

(* The vault walk of the search catalog reads nothing itself: depth first, each directory is
   one NeedDir, then one batch of NeedStamp for its notes (the .md files) among the entries the walk
   will visit; the notes are registered (size, mtime) in listing order, subdirectories
   below MAX_INDEX_DEPTH are listed in turn, deeper ones and entries past MAX_INDEX_FILES per
   directory set trunc. The shell answers each request (ix_walk_resume / ix_walk_stamped). *)
datavtype IxFrames(int,int) =
    | IxFramesNil(0, 0) of ()
    | {s,m,m2,k:nat} IxFramesCons(s + 1, m) of (
          [d:nat] int(d),
          Buf,
          DirList(m),
          [e:nat] int(e),
          Answers(nk_stamp, k),
          IxFrames(s, m2)
      )

datavtype IxWalk =
    {s,m:nat} IxWalkOf of (IxFrames(s, m), Buf, [d:nat] int(d))

datavtype IxWalkStep =
    | IxWalkDone of ()
    | IxWalkDir of (Need(nk_dir), IxWalk)
    | {k:nat} IxWalkStamps of (Needs(nk_stamp, k), IxWalk)

fun ix_walk_start(vault: !Buf, ixf: &IxFiles >> _, ixp: &Buf >> _): IxWalkStep
fun ix_walk_resume(
    w: IxWalk,
    a: Answer(nk_dir),
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    trunc: &int >> _
): IxWalkStep
fun ix_walk_stamped{k:nat}(
    w: IxWalk,
    a: Answers(nk_stamp, k),
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    trunc: &int >> _
): IxWalkStep
fun ix_walk_free(w: IxWalk): void
