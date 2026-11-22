macdef EMBED_BACKGROUND_BUDGET_NS = 4000000L
(* CPU time per frame for shaping off-screen lines of a deferred document. *)
macdef VISUAL_WRAP_BACKGROUND_BUDGET_NS = 6000000L
(* Below this size a full wrap costs less than a frame (~2 ms/KB in Release on the
   fixture), so small documents are shaped synchronously and finish in one frame. *)
macdef VISUAL_DEFER_MIN_BYTES = 4096
macdef EMBED_ESTIMATED_LINES = 4
macdef EMBED_FRAME_PADDING_PIXELS = 8
fun work_scope_empty(): EmbedWorkScope =
  @{active=false,document=the_null_ptr,anchorLine= ~1,scroll=0,height=0,
    foreground=true,childDelta=0,band=EmbedWorkVisible()}
fun work_pins_free{n:nat} .<n>. (pins: EmbedPins(n)): void =
  case+ pins of | ~EmbedPinsNil() => () | ~EmbedPinsCons(path,stamp,key,rest) =>
    let val ()=buf_free(path) in work_pins_free(rest) end
(* Unlinks every work entry in place. *)
fun work_remove_at{n:nat} .<n>. (fuel: int(n),cache: &Cache >> _): void =
  if not(recursion_fuel_available(fuel)) then () else case+ cache of
  | CNil() => ()
  | @CWork(_,pins,rest) => let val tail=rest val ()=work_pins_free(pins)
      val ()=free@(cache) val ()=cache := tail in work_remove_at(fuel-1,cache) end
  | @CCons(_,_,_,_,rest) => let val ()=work_remove_at(fuel-1,rest) prval ()=fold@(cache) in () end
  | @CEmbed(_,_,_,_,_,rest) => let val ()=work_remove_at(fuel-1,rest) prval ()=fold@(cache) in () end
  | @CSelection(_,_,rest) => let val ()=work_remove_at(fuel-1,rest) prval ()=fold@(cache) in () end
  | @CView(_,_,_,rest) => let val ()=work_remove_at(fuel-1,rest) prval ()=fold@(cache) in () end
implement cache_work_begin(cache) = let
  val ()=work_remove_at(airlock_nat(MAX_REC_FUEL),cache)
  val state: EmbedWorkState= @{enabled=true,deadline=0L,pending=false,scope=work_scope_empty()}
in cache := CWork(state,EmbedPinsNil(),cache) end
fun work_state{n:nat} .<n>. (fuel: int(n),cache: !Cache): EmbedWorkState =
  if not(recursion_fuel_available(fuel)) then @{enabled=false,deadline=0L,pending=false,scope=work_scope_empty()} else case+ cache of
  | CNil() => @{enabled=false,deadline=0L,pending=false,scope=work_scope_empty()}
  | CWork(state,pins,rest) => state
  | CCons(p,t,w,h,rest) => work_state(fuel-1,rest)
  | CEmbed(p,s,d,w,h,rest) => work_state(fuel-1,rest)
  | CSelection(s,p,rest) => work_state(fuel-1,rest)
  | CView(p,s,state,rest) => work_state(fuel-1,rest)
fun work_update{n:nat} .<n>. (fuel: int(n),cache: !Cache,state: EmbedWorkState): void =
  if not(recursion_fuel_available(fuel)) then () else case+ cache of
  | CNil() => ()
  | @CWork(old,pins,rest) => (old := state; fold@(cache))
  | CCons(p,t,w,h,rest) => work_update(fuel-1,rest,state)
  | CEmbed(p,s,d,w,h,rest) => work_update(fuel-1,rest,state)
  | CSelection(s,p,rest) => work_update(fuel-1,rest,state)
  | CView(p,s,view,rest) => work_update(fuel-1,rest,state)
fun work_scope(cache: !Cache): EmbedWorkScope = let val state=work_state(airlock_nat(MAX_REC_FUEL),cache) in state.scope end
fun work_set_scope(cache: !Cache,scope: EmbedWorkScope): void = let
  var state: EmbedWorkState=work_state(airlock_nat(MAX_REC_FUEL),cache)
  val ()=state.scope := scope
in work_update(airlock_nat(MAX_REC_FUEL),cache,state) end
fun work_mark_pending(cache: !Cache): void = let
  var state: EmbedWorkState=work_state(airlock_nat(MAX_REC_FUEL),cache)
  val ()=state.pending := true
in work_update(airlock_nat(MAX_REC_FUEL),cache,state) end
implement cache_work_pending(cache) = let val state=work_state(airlock_nat(MAX_REC_FUEL),cache) in state.pending end
fun work_allow(cache: !Cache): bool = let
  var state: EmbedWorkState=work_state(airlock_nat(MAX_REC_FUEL),cache)
in if not(state.scope.active) orelse state.scope.foreground then true else let
    val now=mono_ns()
    val ()=if state.deadline = 0L then state.deadline := now+EMBED_BACKGROUND_BUDGET_NS else ()
    val allowed: bool=now < state.deadline
    val ()=if allowed then () else state.pending := true
    val ()=work_update(airlock_nat(MAX_REC_FUEL),cache,state)
  in allowed end end
fun work_top(d: !Doc,scope: EmbedWorkScope): int =
  iadd(if ilt(scope.anchorLine,0) then 0 else doc_line_y(d,scope.anchorLine),scope.scroll)
fun work_visible(d: !Doc,node: int,scope: EmbedWorkScope): bool = let
  val top=work_top(d,scope) val y=doc_node_y(d,node)
in ilt(y,iadd(top,scope.height)) andalso igt(iadd(y,doc_node_height(d,node)),top) end
fun work_in_band(d: !Doc,node: int,cache: !Cache): bool = let val scope=work_scope(cache)
in if not(scope.active) orelse scope.document <> doc_identity(d) then true else let
    val top=work_top(d,scope) val y=doc_node_y(d,node)
    val visible=work_visible(d,node,scope)
  in case+ scope.band of | EmbedWorkVisible() => visible
    | EmbedWorkOverscan() => not(visible) andalso ilt(y,iadd(top,imul(scope.height,2)))
      andalso igt(iadd(y,doc_node_height(d,node)),isub(top,scope.height)) end end
fun work_focus(d: !Doc,node: int,cache: !Cache): void = let
  var scope: EmbedWorkScope=work_scope(cache)
  val foreground=scope.foreground andalso work_visible(d,node,scope)
  val delta=isub(work_top(d,scope),doc_node_y(d,node))
  val ()=scope.foreground := foreground
  val ()=scope.childDelta := delta
in work_set_scope(cache,scope) end
fun work_has_document{n:nat} .<n>. (fuel: int(n),cache: !Cache,path: !Buf,stamp: EmbedSourceStamp): bool =
  if not(recursion_fuel_available(fuel)) then false else case+ cache of
  | CNil() => false
  | CWork(state,pins,rest) => work_has_document(fuel-1,rest,path,stamp)
  | CCons(p,t,w,h,rest) => work_has_document(fuel-1,rest,path,stamp)
  | CSelection(s,p,rest) => work_has_document(fuel-1,rest,path,stamp)
  | CView(p,s,state,rest) => work_has_document(fuel-1,rest,path,stamp)
  | CEmbed(p,s,d,w,h,rest) => (buffer_equal_from(p,path,0) andalso embedded_source_equal(s,stamp))
    orelse work_has_document(fuel-1,rest,path,stamp)
fun work_pin_exists{n:nat} .<n>. (pins: !EmbedPins(n),path: !Buf,stamp: EmbedSourceStamp,key: VisualKey): bool =
  case+ pins of
  | EmbedPinsNil() => false | EmbedPinsCons(p,s,k,rest) =>
    (buffer_equal_from(p,path,0) andalso embedded_source_equal(s,stamp) andalso visual_key_context_matches(k,key))
    orelse work_pin_exists(rest,path,stamp,key)
fun work_pins_known(pins: !EmbedPinsAll,path: !Buf,stamp: EmbedSourceStamp,key: VisualKey): bool =
  work_pin_exists(pins,path,stamp,key)
fun work_pins_push(pins: &EmbedPinsAll >> EmbedPinsAll,path: Buf,stamp: EmbedSourceStamp,key: VisualKey): void =
  pins := EmbedPinsCons(path,stamp,key,pins)
fun work_pins_add(pins: &EmbedPinsAll >> EmbedPinsAll,go: bool,path: !Buf,stamp: EmbedSourceStamp,key: VisualKey): void =
  if not(go) then () else if work_pins_known(pins,path,stamp,key) then () else let
    var copy: Buf=buf_make(buf_len(path)) val ()=buffer_append_range(copy,path,0,buf_len(path))
  in work_pins_push(pins,copy,stamp,key) end
fun work_pin_add{n:nat} .<n>. (fuel: int(n),cache: !Cache,path: !Buf,stamp: EmbedSourceStamp,key: VisualKey): void =
  if not(recursion_fuel_available(fuel)) then () else case+ cache of
  | CNil() => ()
  | @CWork(state,pins,rest) => let
      val ()=work_pins_add(pins,state.scope.active andalso state.scope.foreground,path,stamp,key)
    in fold@(cache) end
  | CCons(p,t,w,h,rest) => work_pin_add(fuel-1,rest,path,stamp,key)
  | CEmbed(p,s,d,w,h,rest) => work_pin_add(fuel-1,rest,path,stamp,key)
  | CSelection(s,p,rest) => work_pin_add(fuel-1,rest,path,stamp,key)
  | CView(p,s,state,rest) => work_pin_add(fuel-1,rest,path,stamp,key)
extern fun work_clone_pins(cache: !Cache): EmbedPinsAll
extern fun work_promote_documents(cache: &Cache >> _): void
fun work_paint_scope(cache: !Cache,delta: int,height: int): EmbedWorkScope = let
  val previous=work_scope(cache)
  var scope: EmbedWorkScope=previous
  val ()=scope.childDelta := delta
  val ()=scope.height := height
  val ()=scope.foreground := true
  val ()=work_set_scope(cache,scope)
in previous end
