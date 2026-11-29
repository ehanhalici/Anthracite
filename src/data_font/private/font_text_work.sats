staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "mem.sats"

fun font_text_cache_release(slot: Option_vt(FontTextCache)): void
fun font_text_cache_prepare(
    slot: &Option_vt(FontTextCache) >> Option_vt(FontTextCache),
    f: !Font,
    assets: !NativeTextAssets,
    b: !Buf,
    length: int,
    options: FontSpanOptions
): Option_vt(FontSpanFailure)
fun font_text_cache_matches(cache: !FontTextCache, f: !Font, b: !Buf, length: int, px: int): bool
fun font_text_entry_matches{n:nat}(
    key: !Buf,
    layout: !FontSpanLayoutOf(n),
    size: int,
    f: !Font,
    b: !Buf,
    length: int,
    px: int
): bool
fun font_text_chain_release{n:nat}(chain: FontTextChain(n)): void
fun font_text_cache_chain(slot: Option_vt(FontTextCache)): FontTextChainAny
fun font_text_cache_head{n:nat}(chain: FontTextChain(n)): Option_vt(FontTextCache)
fun font_text_cache_select(
    slot: Option_vt(FontTextCache),
    f: !Font,
    b: !Buf,
    length: int,
    px: int
): @(Option_vt(FontTextCache), FontTextChainAny)
(* In place: unlinks the box of the first matching entry and returns it, its tail emptied
   (FontTextEnd when nothing matches); the chain keeps the others in order. No allocation. *)
fun font_text_chain_unlink{n:nat}(
    chain: &FontTextChain(n) >> [m:nat] FontTextChain(m),
    f: !Font,
    b: !Buf,
    length: int,
    px: int
): FontTextChainAny
fun font_text_cache_retain(slot: Option_vt(FontTextCache), count: int, bytes: int): FontTextChainAny
