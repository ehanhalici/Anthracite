staload "mem.sats"

(* ---- Three-way merge of a note's text, by lines -----------------------------------

   base: the note as it was when the unwritten edits began; ours: the editor's text;
   theirs: what another program wrote. The merge is a sequence of chunks that covers all
   three texts: unchanged chunks, and changes of one side, of both sides alike, or of both
   sides differently (a conflict). Every changed side of a chunk is decided by the user:
   taken into the result or rejected. The result holds the base's lines where nothing was
   taken; where both sides of a conflict are taken, ours come first. Pure: no input or
   output. *)
datatype MergeSide =
      MergeBase
    | MergeOurs
    | MergeTheirs

datatype ChunkKind =
      ChunkSame
    | ChunkOurs
    | ChunkTheirs
    | ChunkAgreed
    | ChunkConflict

datatype MergeChoice =
      ChoicePending
    | ChoiceTaken
    | ChoiceRejected

(* The line ranges [lo, hi) of a chunk in the three texts. *)
typedef MergeChunk = @{
    kind = ChunkKind,
    blo = int,
    bhi = int,
    olo = int,
    ohi = int,
    tlo = int,
    thi = int
}

(* texts and their line starts, the chunk table and its length *)
datavtype Merge =
    MergeOf of (Buf, Buf, Buf, Buf, Buf, Buf, Buf, int)

(* Takes the three texts. *)
fun merge_open(base: Buf, ours: Buf, theirs: Buf): Merge
fun merge_free(m: Merge): void
fun merge_chunks(m: !Merge): [n:nat] int(n)
fun merge_chunk(m: !Merge >> _, c: int): MergeChunk
fun merge_choice(m: !Merge >> _, c: int, side: MergeSide): MergeChoice
(* Takes (take) or rejects a side of chunk c; a change both sides made alike is decided for
   both at once. A side the chunk did not change is left alone. *)
fun merge_choose(m: !Merge >> _, c: int, side: MergeSide, take: bool): void
(* The sides still to decide. *)
fun merge_pending(m: !Merge >> _): [n:nat] int(n)
(* Takes every pending change that is not a conflict. *)
fun merge_take_clean(m: !Merge >> _): void
(* Line `line` of a text, without its newline, appended to dst. *)
fun merge_line(m: !Merge >> _, side: MergeSide, line: int, dst: &Buf >> _): void
(* The merged text of the choices so far. *)
fun merge_result(m: !Merge >> _, dst: &Buf >> _): void
