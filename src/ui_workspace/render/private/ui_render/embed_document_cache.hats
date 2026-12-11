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

fun embed_source{l:int}(c: &Cache >> _, shown: !Buf, outer: int(l)): EmbedSource(l) =
    if outer >= MAX_EMBED_DEPTH then
        EmbedTooDeep()
    else if ieq(buf_len(shown), 0) then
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

fun obtain_embed_doc(
    c: &Cache >> _,
    shown: !Buf,
    path: string,
    mtime: EmbedSourceStamp,
    level: int
): @(Doc, bool) = let

in
    if cache_view_busy(c.views, shown) then
        @(doc_open(), false)
    else let
        val cached = cache_take_embed(c, shown, mtime)
    in
        case+ cached of
        | ~Some_vt(child) => let
                val () = performance_note(PERF_EMBED_HITS, 1)
                val () = doc_set_embed_level(child, level)
                val () = cache_view_begin(c, shown, mtime)
            in
                @(child, true)
            end
        (* A miss reads the note through the shell: until it is answered the embed is not loaded. *)
        | ~None_vt() => (
                case+ memo_take_note(c, shown) of
                | ~None_vt() => @(doc_open(), false)
                | ~Some_vt(note) => let
                        val () = performance_note(PERF_EMBED_MISSES, 1)
                        var child: Doc = doc_open()
                        val loaded = embedded_doc_load(child, path, level, note)
                        val () =
                            if loaded then
                                cache_view_begin(c, shown, mtime)
                            else
                                ()
                    in
                        @(child, loaded)
                    end
            )
    end
end

fun save_embed_cache(
    c: &Cache >> _,
    shown: !Buf,
    mtime: EmbedSourceStamp,
    child: Doc,
    width: int,
    height: PxSumNat
): void = let
    val () = cache_view_store(c, shown, mtime, child)
    val () = cache_view_end_at(c, shown)
    var path = buf_make(buf_len(shown))
    val () = buffer_append_range(path, shown, 0, buf_len(shown))
in
    cache_put_embed(c, path, mtime, child, width, height)
end

(* The document of a ready source taken from the cache, or why it is not: its answer still
   waited for (Asked) or the note could not be read (Unread). A taken document goes back with
   save_embed_cache (or is held on by the caller). *)
datavtype EmbedTake =
    | EmbedTaken of (Doc)
    | EmbedAsked of ()
    | EmbedUnread of ()

fun embed_take(c: &Cache >> _, shown: !Buf, stamp: EmbedSourceStamp, level: int): EmbedTake = let
    val @(child, loaded) = obtain_embed_doc(c, shown, buf_cstr(shown), stamp, level)
in
    if loaded then
        EmbedTaken(child)
    else let
        val pending = memo_note_pending(c, shown)
        val () = doc_free(child)
    in
        if pending then EmbedAsked() else EmbedUnread()
    end
end

(* A note opened or not, for the callers that only need its document: the source is ready and
   the document taken (Opened, with the source's stamp), or whatever kept it shut. *)
datavtype EmbedOpen(int) =
    | {l:int | l < MAX_EMBED_DEPTH} EmbedOpened(l) of (Doc, EmbedSourceStamp)
    | {l:int} EmbedShut(l)

fun embed_open{l:int}(c: &Cache >> _, shown: !Buf, outer: int(l)): EmbedOpen(l) =
    case+ embed_source(c, shown, outer) of
    | ~EmbedTooDeep() => EmbedShut()
    | ~EmbedPending() => EmbedShut()
    | ~EmbedMissing() => EmbedShut()
    | ~EmbedReady(stamp) => (
            case+ embed_take(c, shown, stamp, outer + 1) of
            | ~EmbedTaken(child) => EmbedOpened(child, stamp)
            | ~EmbedAsked() => EmbedShut()
            | ~EmbedUnread() => EmbedShut()
        )
