macdef MAX_EMBED_VIEW_ENTRIES = 128
macdef MAX_EMBED_VIEW_BYTES = 67108864LL
macdef EMBED_VIEW_OBJECT_ALLOWANCE_BYTES = 2048LL
fun view_path_copy(path: !Buf): Buf = let var copy=buf_make(buf_len(path))
  val ()=buffer_append_range(copy,path,0,buf_len(path))
in copy end
fun view_pending(state: !EmbedViewState): bool = case+ state of | EmbedViewPending() => true | EmbedViewReady(key,g) => false
fun cache_view_busy{n:nat} .<n>. (fuel: int(n),cache: !Cache,path: !Buf): bool =
  if not(recursion_fuel_available(fuel)) then false else case+ cache of
  | CNil() => false | CCons(p,t,w,h,rest) => cache_view_busy(fuel-1,rest,path)
  | CWork(state,pins,rest) => cache_view_busy(fuel-1,rest,path)
  | CEmbed(p,s,d,w,h,rest) => cache_view_busy(fuel-1,rest,path)
  | CSelection(s,p,rest) => cache_view_busy(fuel-1,rest,path)
  | CView(p,stamp,state,rest) => let val pending=case+ state of | EmbedViewPending() => true | EmbedViewReady(key,g) => false
    in (pending andalso buffer_equal_from(p,path,0)) orelse cache_view_busy(fuel-1,rest,path) end
fun cache_view_source_active{n:nat} .<n>. (fuel: int(n),cache: !Cache,source: EmbedSourceStamp): bool =
  if not(recursion_fuel_available(fuel)) then false else case+ cache of
  | CNil() => false | CCons(p,t,w,h,rest) => cache_view_source_active(fuel-1,rest,source)
  | CWork(state,pins,rest) => cache_view_source_active(fuel-1,rest,source)
  | CEmbed(p,s,d,w,h,rest) => cache_view_source_active(fuel-1,rest,source)
  | CSelection(s,p,rest) => cache_view_source_active(fuel-1,rest,source)
  | CView(p,stamp,state,rest) => let val pending=case+ state of | EmbedViewPending() => true | EmbedViewReady(key,g) => false
    in (pending andalso embedded_source_equal(stamp,source)) orelse cache_view_source_active(fuel-1,rest,source) end
fun cache_view_begin(cache: &Cache >> _,path: !Buf,stamp: EmbedSourceStamp): void =
  cache := CView(view_path_copy(path),stamp,EmbedViewPending(),cache)
(* Removes the pending view of path, in place (other cells are kept as they are). *)
fun cache_view_end_at{n:nat} .<n>. (fuel: int(n),cache: &Cache >> _,path: !Buf): void =
  if not(recursion_fuel_available(fuel)) then () else case+ cache of
  | CNil() => ()
  | @CWork(_,_,rest) => let val ()=cache_view_end_at(fuel-1,rest,path) prval ()=fold@(cache) in () end
  | @CCons(_,_,_,_,rest) => let val ()=cache_view_end_at(fuel-1,rest,path) prval ()=fold@(cache) in () end
  | @CEmbed(_,_,_,_,_,rest) => let val ()=cache_view_end_at(fuel-1,rest,path) prval ()=fold@(cache) in () end
  | @CSelection(_,_,rest) => let val ()=cache_view_end_at(fuel-1,rest,path) prval ()=fold@(cache) in () end
  | @CView(p,_,state,rest) =>
    if view_pending(state) andalso buffer_equal_from(p,path,0) then let
      val tail=rest val ()=buf_free(p) val old=state val ()=cache_view_release(old) val ()=free@(cache)
    in cache := tail end
    else let val ()=cache_view_end_at(fuel-1,rest,path) prval ()=fold@(cache) in () end
(* Unlinks the ready view of (path, stamp, key) in place and returns its geometry. *)
fun view_matches(saved: !Buf,old_stamp: EmbedSourceStamp,state: !EmbedViewState,path: !Buf,stamp: EmbedSourceStamp,key: VisualKey): bool =
  case+ state of | EmbedViewPending() => false
  | EmbedViewReady(old_key,g) => buffer_equal_from(saved,path,0) andalso embedded_source_equal(old_stamp,stamp)
    andalso visual_key_context_matches(old_key,key)
fun cache_view_take_at{n:nat} .<n>. (fuel: int(n),cache: &Cache >> _,path: !Buf,stamp: EmbedSourceStamp,key: VisualKey): Option_vt(DocGeometry) =
  if not(recursion_fuel_available(fuel)) then None_vt() else case+ cache of
  | CNil() => None_vt()
  | @CWork(_,_,rest) => let val r=cache_view_take_at(fuel-1,rest,path,stamp,key) prval ()=fold@(cache) in r end
  | @CCons(_,_,_,_,rest) => let val r=cache_view_take_at(fuel-1,rest,path,stamp,key) prval ()=fold@(cache) in r end
  | @CEmbed(_,_,_,_,_,rest) => let val r=cache_view_take_at(fuel-1,rest,path,stamp,key) prval ()=fold@(cache) in r end
  | @CSelection(_,_,rest) => let val r=cache_view_take_at(fuel-1,rest,path,stamp,key) prval ()=fold@(cache) in r end
  | @CView(saved,old_stamp,state,rest) =>
    if view_matches(saved,old_stamp,state,path,stamp,key) then let
      val tail=rest val ()=buf_free(saved) val old=state val ()=free@(cache) val ()=cache := tail
    in case+ old of | ~EmbedViewReady(k,geometry) => Some_vt(geometry) | ~EmbedViewPending() => None_vt() end
    else let val r=cache_view_take_at(fuel-1,rest,path,stamp,key) prval ()=fold@(cache) in r end
fun cache_view_restore(f: !Font,doc: !Doc,cache: &Cache >> _,path: !Buf,width: int): bool = let
  val stamp=embedded_source_stamp(buf_cstr(path)) val key=visual_layout_key(f,doc,width,ViewRead)
  val geometry=cache_view_take_at(airlock_nat(MAX_REC_FUEL),cache,path,stamp,key)
in case+ geometry of | ~None_vt() => false | ~Some_vt(snapshot) => (doc_geometry_put(doc,snapshot); true) end
fun view_charge(path: !Buf,geometry: !DocGeometry): llint =
  doc_geometry_bytes(geometry)+g0int2int_int_llint(buf_cap(path))+EMBED_VIEW_OBJECT_ALLOWANCE_BYTES
fun view_pin_matches{b:bool}(path: !Buf,stamp: EmbedSourceStamp,key: VisualKey,pinned: !Buf,selection: !option_vt(EmbeddedSelection,b)): bool =
  case+ selection of | None_vt() => false | Some_vt(info) =>
    buffer_equal_from(path,pinned,0) andalso embedded_source_equal(stamp,info.source) andalso visual_key_context_matches(key,info.view)
fun view_pin_charge{n:nat}{b:bool} .<n>. (fuel: int(n),cache: !Cache,pinned: !Buf,selection: !option_vt(EmbeddedSelection,b)): llint =
  if not(recursion_fuel_available(fuel)) then 0LL else case+ cache of
  | CNil() => 0LL | CCons(p,t,w,h,rest) => view_pin_charge(fuel-1,rest,pinned,selection)
  | CWork(state,pins,rest) => view_pin_charge(fuel-1,rest,pinned,selection)
  | CEmbed(p,s,d,w,h,rest) => view_pin_charge(fuel-1,rest,pinned,selection)
  | CSelection(s,p,rest) => view_pin_charge(fuel-1,rest,pinned,selection)
  | CView(p,s,state,rest) => let
    val charge: llint=case+ state of | EmbedViewPending() => 0LL
      | EmbedViewReady(key,geometry) => if view_pin_matches(p,s,key,pinned,selection) then view_charge(p,geometry) else 0LL
    in if g0int_gt_llint(charge,0LL) andalso g0int_lte_llint(charge,MAX_EMBED_VIEW_BYTES) then charge else view_pin_charge(fuel-1,rest,pinned,selection) end
(* Keeps ready views while the count and byte limits hold (the pinned selection
   view is reserved first); frees the others in place. *)
fun view_retained{b:bool}(path: !Buf,stamp: EmbedSourceStamp,key: VisualKey,geometry: !DocGeometry,
  count: &int >> _,bytes: &llint >> _,pinned: !Buf,selection: !option_vt(EmbeddedSelection,b),reserved: &bool >> _): bool = let
  val charge=view_charge(path,geometry)
  val selected=reserved andalso view_pin_matches(path,stamp,key,pinned,selection)
  val retain=selected orelse (ilt(count,MAX_EMBED_VIEW_ENTRIES) andalso bytes+charge <= MAX_EMBED_VIEW_BYTES)
  val ()=if not(retain) then () else if selected then reserved := false else (count := iadd(count,1); bytes := bytes+charge)
in retain end
fun cache_view_trim_at{n:nat}{b:bool} .<n>. (fuel: int(n),cache: &Cache >> _,count: &int >> _,bytes: &llint >> _,
  pinned: !Buf,selection: !option_vt(EmbeddedSelection,b),reserved: &bool >> _): void =
  if not(recursion_fuel_available(fuel)) then () else case+ cache of
  | CNil() => ()
  | @CWork(_,_,rest) => let val ()=cache_view_trim_at(fuel-1,rest,count,bytes,pinned,selection,reserved) prval ()=fold@(cache) in () end
  | @CCons(_,_,_,_,rest) => let val ()=cache_view_trim_at(fuel-1,rest,count,bytes,pinned,selection,reserved) prval ()=fold@(cache) in () end
  | @CEmbed(_,_,_,_,_,rest) => let val ()=cache_view_trim_at(fuel-1,rest,count,bytes,pinned,selection,reserved) prval ()=fold@(cache) in () end
  | @CSelection(_,_,rest) => let val ()=cache_view_trim_at(fuel-1,rest,count,bytes,pinned,selection,reserved) prval ()=fold@(cache) in () end
  | @CView(p,s,state,rest) => let
      val keep=(case+ state of | EmbedViewPending() => true
        | EmbedViewReady(key,geometry) => view_retained(p,s,key,geometry,count,bytes,pinned,selection,reserved)): bool
    in if keep then let val ()=cache_view_trim_at(fuel-1,rest,count,bytes,pinned,selection,reserved) prval ()=fold@(cache) in () end
      else let val tail=rest val ()=buf_free(p) val old=state val ()=cache_view_release(old) val ()=free@(cache) val ()=cache := tail
        in cache_view_trim_at(fuel-1,cache,count,bytes,pinned,selection,reserved) end end
extern fun work_promote_views(cache: &Cache >> _): void
fun trim_selected_views{b:bool}(cache: &Cache >> _,pinned: Buf,selection: option_vt(EmbeddedSelection,b)): void = let
  val reserve: llint=if igt(buf_len(pinned),0) then view_pin_charge(airlock_nat(MAX_REC_FUEL),cache,pinned,selection) else 0LL
  var bytes: llint=reserve var reserved: bool=g0int_gt_llint(reserve,0LL) var count: int=if reserved then 1 else 0
  val ()=cache_view_trim_at(airlock_nat(MAX_REC_FUEL),cache,count,bytes,pinned,selection,reserved)
  val ()=selection_info_dispose(selection)
in buf_free(pinned) end
fun cache_trim_views_overflow(cache: &Cache >> _): void = let
  val ()=work_promote_views(cache)
  var pinned: Buf=buf_make(0) val ()=cache_pin_path(cache,pinned)
  val selection=cache_pin_info(cache)
in trim_selected_views(cache,pinned,selection) end
fun cache_trim_views(cache: &Cache >> _): void = let val stats=cache_embed_stats(cache)
in if igt(stats.views,MAX_EMBED_VIEW_ENTRIES) orelse stats.viewBytes > MAX_EMBED_VIEW_BYTES
  then cache_trim_views_overflow(cache) else () end
fun cache_view_store(cache: &Cache >> _,path: !Buf,stamp: EmbedSourceStamp,doc: !Doc): void = let
  val geometry=doc_geometry_take(doc)
  val key=doc_geometry_key(geometry)
in case+ key of | ~None_vt() => doc_geometry_put(doc,geometry)
  | ~Some_vt(context) => let
      val ()=work_pin_add(airlock_nat(MAX_REC_FUEL),cache,path,stamp,context)
      val ()=cache := CView(view_path_copy(path),stamp,EmbedViewReady(context,geometry),cache)
    in cache_trim_views(cache) end end
fun view_stats_add(state: !EmbedViewState,path: !Buf,stats: EmbedCacheStats): EmbedCacheStats = case+ state of
  | EmbedViewPending() => @{documents=stats.documents,views=stats.views,pending=iadd(stats.pending,1),viewBytes=stats.viewBytes}
  | EmbedViewReady(key,geometry) =>
    @{documents=stats.documents,views=iadd(stats.views,1),pending=stats.pending,
      viewBytes=stats.viewBytes+doc_geometry_bytes(geometry)+g0int2int_int_llint(buf_cap(path))+EMBED_VIEW_OBJECT_ALLOWANCE_BYTES}
fun view_cache_stats{n:nat} .<n>. (fuel: int(n),cache: !Cache,stats: EmbedCacheStats): EmbedCacheStats =
  if not(recursion_fuel_available(fuel)) then stats else case+ cache of
  | CNil() => stats | CCons(p,t,w,h,rest) => view_cache_stats(fuel-1,rest,stats)
  | CWork(state,pins,rest) => view_cache_stats(fuel-1,rest,stats)
  | CSelection(s,p,rest) => view_cache_stats(fuel-1,rest,stats)
  | CEmbed(p,s,d,w,h,rest) => let var updated: EmbedCacheStats=stats val ()=updated.documents := iadd(updated.documents,1)
    in view_cache_stats(fuel-1,rest,updated) end
  | CView(p,s,state,rest) => view_cache_stats(fuel-1,rest,view_stats_add(state,p,stats))
implement cache_embed_stats(cache) = view_cache_stats(airlock_nat(MAX_REC_FUEL),cache,@{documents=0,views=0,pending=0,viewBytes=0LL})
