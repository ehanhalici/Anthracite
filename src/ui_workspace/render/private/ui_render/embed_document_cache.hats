(* r: the renderer, whose time source times the parse of a loaded embed (AST_REPARSE). *)
fun obtain_embed_doc(
    r: !Rend,
    c: &Cache >> _,
    shown: !Buf,
    path: string,
    mtime: EmbedSourceStamp,
    level: int
): @(Doc, bool) = let

in
    if cache_view_busy(c, shown) then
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
                        val () = doc_set_clock(child, rend_clock(r))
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
    height: int
): void = let
    val () = cache_view_store(c, shown, mtime, child)
    val () = cache_view_end_at(c, shown)
    var path = buf_make(buf_len(shown))
    val () = buffer_append_range(path, shown, 0, buf_len(shown))
in
    c := cache_put_embed(c, path, mtime, child, width, height)
end
