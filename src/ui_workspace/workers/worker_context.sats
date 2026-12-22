(* Per-worker state, created and used only on its worker thread: its capability, a Font opened
   from the main Font's face files (line shaping) and the compiled pattern of
   the last query (search) with that query's bytes, and its file cache. *)
staload "mem.sats"
staload "data_font/resources/font.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_file_cache.sats"
staload "ingress/ingress.sats"

(* The thread's capability (opened at its entry): the worker's jobs answer their requests
   (effect/need.sats) under it. *)
datavtype WorkerContext =
    WorkerContext of (
        WorkerIngress | Option_vt(Font),
        (* the source id of the main Font it was opened from, 0 before one is *)
        Nat,
        Option_vt(LiteralPattern),
        Buf,
        FileCache
    )
