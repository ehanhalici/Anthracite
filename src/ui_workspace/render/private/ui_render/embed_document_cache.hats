(* What the source of a note embedded in a document at embed level l (0 for a document of its
   own) says: the one ladder every embed path starts with. The note's level is l + 1 and the
   depth limit is MAX_EMBED_DEPTH, checked first (a level past it is not looked up); a source
   not answered yet is Pending, an answered one that is not there (or an empty path, which names
   none) is Missing; Ready carries its stamp and the fact that the note's level is within the
   limit. *)
datavtype EmbedSource(int) =
    | {l:int} EmbedPending(l)
    | {l:int} EmbedMissing(l)
    | {l:int | l >= MAX_EMBED_DEPTH} EmbedTooDeep(l)
    | {l:int | l < MAX_EMBED_DEPTH} EmbedReady(l) of (EmbedSourceStamp)

fn embed_source{l:nat}(c: &Cache >> _, shown: !Buf, outer: int(l)):<1> EmbedSource(l) =
    if outer >= MAX_EMBED_DEPTH then
        EmbedTooDeep()
    else if buf_len(shown) = 0 then
        EmbedMissing()
    else let
        val @(known, stamp) = memo_stamp_state(c, shown)
    in
        if not(known) then
            EmbedPending()
        else if not(stamp.exists) then
            EmbedMissing()
        else
            EmbedReady(stamp)
    end

(* The document of a ready source taken from the cache, or why it is not: its answer still
   waited for (Asked) or the note could not be read (Unread). A taken document goes back with
   save_embed_cache (or is held on by the caller). *)
datavtype EmbedTake =
    | EmbedTaken of (Doc)
    | EmbedAsked of ()
    | EmbedUnread of ()

fn embed_not_taken(c: &Cache >> _, shown: !Buf):<1> EmbedTake =
    if memo_note_pending(c, shown) then
        EmbedAsked()
    else
        EmbedUnread()

(* The note as the shell read it, loaded into a document of its own. *)
fn embed_load(
    c: &Cache >> _,
    shown: !Buf,
    stamp: EmbedSourceStamp,
    level: Nat,
    note: NoteRead
):<1> EmbedTake = let
    var loaded: Doc = doc_open()
    val load = embedded_doc_load(loaded, buf_cstr(shown), level, note)
    val child = loaded
in
    case+ load of
    | ~DocLoaded() => let
            val () = cache_doc_work_add(c, doc_work_take(child))
            val () = cache_view_begin(c, shown, stamp)
        in
            EmbedTaken(child)
        end
    | ~DocLoadMissing() => let
            val () = cache_doc_work_add(c, doc_free(child))
        in
            embed_not_taken(c, shown)
        end
    | ~DocLoadRejected(_) => let
            val () = cache_doc_work_add(c, doc_free(child))
        in
            embed_not_taken(c, shown)
        end
end

fn embed_take(
    f: !Font,
    c: &Cache >> _,
    shown: !Buf,
    stamp: EmbedSourceStamp,
    level: Nat
):<1> EmbedTake =
    if cache_view_busy(c.views, shown) then
        embed_not_taken(c, shown)
    else
        case+ cache_take_embed(c, shown, stamp) of
        | ~Some_vt(child) => let
                val () = font_count(f, CountEmbedHits)
                val () = doc_set_embed_level(child, level)
                val () = cache_view_begin(c, shown, stamp)
            in
                EmbedTaken(child)
            end
        (* A miss reads the note through the shell: until it is answered the embed is not loaded. *)
        | ~None_vt() =>
            case+ memo_take_note(c, shown) of
            | ~None_vt() => embed_not_taken(c, shown)
            | ~Some_vt(note) => let
                    val () = font_count(f, CountEmbedMisses)
                in
                    embed_load(c, shown, stamp, level, note)
                end

fn save_embed_cache(
    c: &Cache >> _,
    shown: !Buf,
    mtime: EmbedSourceStamp,
    child: Doc,
    width: PxNat,
    height: PxSumNat
):<1> void = let
    val () = cache_view_store(c, shown, mtime, child)
    val () = cache_view_end_at(c, shown)
    var path = buf_make(buf_len(shown))
    val () = buffer_append_all(path, shown)
in
    cache_put_embed(c, path, mtime, child, width, height)
end

(* A note opened or not, for the callers that only need its document: the source is ready and
   the document taken (Opened, with the source's stamp), or whatever kept it shut. *)
datavtype EmbedOpen(int) =
    | {l:int | l < MAX_EMBED_DEPTH} EmbedOpened(l) of (Doc, EmbedSourceStamp)
    | {l:int} EmbedShut(l)

fn embed_open{l:nat}(f: !Font, c: &Cache >> _, shown: !Buf, outer: int(l)):<1> EmbedOpen(l) =
    case+ embed_source(c, shown, outer) of
    | ~EmbedTooDeep() => EmbedShut()
    | ~EmbedPending() => EmbedShut()
    | ~EmbedMissing() => EmbedShut()
    | ~EmbedReady(stamp) =>
        case+ embed_take(f, c, shown, stamp, outer + 1) of
        | ~EmbedTaken(child) => EmbedOpened(child, stamp)
        | ~EmbedAsked() => EmbedShut()
        | ~EmbedUnread() => EmbedShut()
