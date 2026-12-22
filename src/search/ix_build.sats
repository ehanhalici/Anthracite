#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "search/ix_store.sats"
staload "effect/need.sats"

(* The vault walk of the search catalog reads nothing itself: depth first, each directory is
   one NeedDir, then one batch of NeedStamp for its notes (the .md files) among the entries the walk
   will visit; the notes are registered with their sizes in listing order, subdirectories
   below MAX_INDEX_DEPTH are listed in turn; deeper ones and entries past MAX_INDEX_FILES per
   directory are passed over and make the catalog IxCoverCut, as does a directory that could not be
   opened or listed to its end (the notes it told of are registered). The shell answers each
   request (ix_walk_resume / ix_walk_stamped). *)

(* Whether the catalog holds every note of the vault. *)
datatype IxCover =
    | IxCoverWhole
    | IxCoverCut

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

fun ix_walk_start(vault: !Buf, ixf: &IxFiles >> _, ixp: &Buf >> _):<1> IxWalkStep
fun ix_walk_resume(
    w: IxWalk,
    a: Answer(nk_dir),
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    cover: &IxCover >> _
):<1> IxWalkStep
fun ix_walk_stamped{k:nat}(
    w: IxWalk,
    a: Answers(nk_stamp, k),
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    cover: &IxCover >> _
):<1> IxWalkStep
fun ix_walk_free(w: IxWalk):<1> void
