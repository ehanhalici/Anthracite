#define ATS_DYNLOADFLAG 0

staload "mem.sats"
staload "search/ix_store.sats"
staload "effect/need.sats"
staload "ui_workspace/common/ui_common.sats"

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

(* What the walk visits of one directory's listing, in its order: m entries, k of them notes. A
   subdirectory carries its name; a note's path comes back with its stamp. *)
datavtype IxEntries(int,int) =
    | IxEntriesNil(0, 0) of ()
    | {m,k:nat} IxEntriesDir(m + 1, k) of (Buf, IxEntries(m, k))
    | {m,k:nat} IxEntriesNote(m + 1, k + 1) of (IxEntries(m, k))

(* A frame: the levels left below the directory, its path, its entries left and the answers of
   their notes, one for each. *)
datavtype IxFrames(int,int) =
    | IxFramesNil(0, 0) of ()
    | {s,m,m2,k:nat} IxFramesCons(s + 1, m) of (
          [d:nat] int(d),
          Buf,
          IxEntries(m, k),
          Answers(nk_stamp, k),
          IxFrames(s, m2)
      )

(* The walk while a directory is listed: the frames above it, the path table, its levels left. *)
datavtype IxWalk =
    {s,m:nat} IxWalkOf of (IxFrames(s, m), Buf, [d:nat] int(d))

(* The walk while the stamps of k notes are asked: the frame they belong to, without them, and what
   IxWalkOf holds. *)
datavtype IxStampWalk(int) =
    {s,m,m2,k:nat} IxStampWalkOf(k) of ([d:nat] int(d), Buf, IxEntries(m, k), IxFrames(s, m2), Buf)

datavtype IxWalkStep =
    | IxWalkDone of ()
    | IxWalkDir of (Need(nk_dir), IxWalk)
    | {k:nat} IxWalkStamps of (Needs(nk_stamp, k), IxStampWalk(k))

fun ix_walk_start(vault: !Buf, ixf: &IxFiles >> _, ixp: &Buf >> _):<1> IxWalkStep
fun ix_walk_resume(
    w: IxWalk,
    a: Answer(nk_dir),
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    cover: &IxCover >> _
):<1> IxWalkStep
fun ix_walk_stamped{k:nat}(
    w: IxStampWalk(k),
    a: Answers(nk_stamp, k),
    ixf: &IxFiles >> _,
    ixp: &Buf >> _,
    cover: &IxCover >> _
):<1> IxWalkStep
fun ix_walk_free(w: IxWalk):<1> void
fun ix_stamp_walk_free{k:nat}(w: IxStampWalk(k)):<1> void

(* The path of catalog record i after the bytes of path; RangeOutside when the record's range is no
   range of the paths. *)
fun ix_file_path{n:nat}{i:nat | i < n}(
    files: !IxFilesOf(n),
    paths: !Buf,
    i: int(i),
    path: &Buf >> Buf
):<1> RangeCopy
