staload "mem.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/text/font_text_metrics.sats"
(* Entries behind the head are a chain indexed by its length, so release, search and trimming recurse on the structure. *)
datavtype FontTextChain(n:int) = FontTextEnd(0) | {n:nat} FontTextLink(n+1) of (Buf,FontSpanLayout,int,FontTextChain(n))
vtypedef FontTextChainAny = [n:nat] FontTextChain(n)
datavtype FontTextCache = {n:nat} FontTextCache of (Buf,FontSpanLayout,int,FontTextChain(n))
datavtype FontTextSession = FontTextSession of (NativeTextAssets,Option_vt(FontTextCache),int,int,FontTextMetrics)
datavtype FontTextEnable = FontTextEnabled | FontTextAlreadyEnabled | FontTextAssetsFailed of NativeAssetError
datavtype FontTextResult = FontTextValue of int | FontTextInactive | FontTextFailed of FontSpanFailure
