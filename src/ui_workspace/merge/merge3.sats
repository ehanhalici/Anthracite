staload "mem.sats"
staload "foundation/arith.sats"
staload "flag.sats"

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
    | ChoiceDeclined

(* ---- The stored form (private to merge3.dats; the types stand here because the owner is a
   datavtype) ----

   A text is read by lines: at most MERGE_LINES of them (a text with more keeps its remaining
   lines as the last one), each a span inside the text's capacity n. A line of the chunk
   table is a coordinate of one of the three texts, 0..L, or ~1 for a coordinate that no line
   of the text has (a coordinate is parsed against the line count once, when the chunk is
   made). *)
stadef MERGE_LINES = 8388607
(* The chunk table: at most two chunks per hunk and one more, over the hunks of both sides. *)
stadef MERGE_CHUNKS = 67108863
(* The line ranges [lo, hi) of a chunk in the three texts; ~1 for a coordinate no line has. *)
typedef MergeEdge = [v:int | ~1 <= v; v <= MERGE_LINES] int(v)

typedef MergeChunk = @{
    kind = ChunkKind,
    blo = MergeEdge,
    bhi = MergeEdge,
    olo = MergeEdge,
    ohi = MergeEdge,
    tlo = MergeEdge,
    thi = MergeEdge
}

(* What a text of capacity n and L lines satisfies. *)
stadef TEXT_OK(n:int,L:int) = n <= SZ_MAX && L <= MERGE_LINES

typedef Span(n:int) = [s,k:nat | s + k <= n] @{
    off = int(s),
    len = int(k)
}

datavtype TextOf(int,int) =
    | {n,L:nat | TEXT_OK(n,L)}{l:addr} TextOf(n, L) of (BufN(n), arrayptr(Span(n), l, L), int(L))

typedef Edge(L:int) = [v:int | ~1 <= v; v <= L] int(v)

typedef Chunk(lb:int,lo:int,lt:int) = @{
    kind = ChunkKind,
    blo = Edge(lb),
    bhi = Edge(lb),
    olo = Edge(lo),
    ohi = Edge(lo),
    tlo = Edge(lt),
    thi = Edge(lt),
    oc = MergeChoice,
    tc = MergeChoice
}

(* the three texts, the chunk table (capacity, then the chunks in use) *)
datavtype Merge =
    | {cb,co,ct,lb,lo,lt:nat | TEXT_OK(cb,lb); TEXT_OK(co,lo); TEXT_OK(ct,lt)}{cc,cn:nat |
          cn <= cc;
          cc <= MERGE_CHUNKS
      }{l:addr} MergeOf of (
          TextOf(cb, lb),
          TextOf(co, lo),
          TextOf(ct, lt),
          arrayptr(Chunk(lb, lo, lt), l, cc),
          int(cc),
          int(cn)
      )

(* Takes the three texts. *)
fun merge_open(base: Buf, ours: Buf, theirs: Buf):<1> Merge
fun merge_free(m: Merge):<1> void
fun merge_chunks(m: !Merge):<> [n:nat | n <= MERGE_CHUNKS] int(n)
(* A chunk number past the table names none: an empty unchanged chunk, a pending choice. *)
fun merge_chunk(m: !Merge >> _, c: Nat):<> MergeChunk
fun merge_choice(m: !Merge >> _, c: Nat, side: MergeSide):<> MergeChoice
(* Takes (On) or rejects (Off) a side of chunk c; a change both sides made alike is decided for
   both at once. A side the chunk did not change is left alone. *)
fun merge_choose(m: !Merge >> _, c: Nat, side: MergeSide, take: Toggle):<1> void
(* The sides still to decide. *)
fun merge_pending(m: !Merge >> _):<> [n:nat] int(n)
(* Takes every pending change that is not a conflict. *)
fun merge_take_clean(m: !Merge >> _):<!wrt> void
(* Line `line` of a text, without its newline, appended to dst; nothing when the text has no such
   line. *)
fun merge_line(m: !Merge >> _, side: MergeSide, line: Int, dst: &Buf >> _):<1> void
(* The merged text of the choices so far. *)
fun merge_result(m: !Merge >> _, dst: &Buf >> _):<1> void
