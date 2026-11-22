(* Destination passing: each copied cell is linked before its tail is filled. *)
fun clone_pins_into{n:nat} .<n>. (pins: !EmbedPins(n),dst: &EmbedPins(n)? >> EmbedPins(n)): void =
  case+ pins of
  | EmbedPinsNil() => dst := EmbedPinsNil()
  | EmbedPinsCons(path,stamp,key,rest) => let
      val ()=dst := EmbedPinsCons{0}(view_path_copy(path),stamp,key,_)
      val+ EmbedPinsCons(_,_,_,tail)=dst
      val ()=clone_pins_into(rest,tail) prval ()=fold@(dst)
    in () end
fun clone_work_pins{n:nat}(pins: !EmbedPins(n)): EmbedPins(n) = let
  var copy: EmbedPins(n)? val ()=clone_pins_into(pins,copy)
in copy end
fun find_work_pins{n:nat} .<n>. (fuel: int(n),cache: !Cache): EmbedPinsAll =
  if not(recursion_fuel_available(fuel)) then EmbedPinsNil() else case+ cache of
  | CNil() => EmbedPinsNil() | CWork(state,pins,rest) => clone_work_pins(pins)
  | CCons(p,t,w,h,rest) => find_work_pins(fuel-1,rest)
  | CEmbed(p,s,d,w,h,rest) => find_work_pins(fuel-1,rest)
  | CSelection(s,p,rest) => find_work_pins(fuel-1,rest)
  | CView(p,s,state,rest) => find_work_pins(fuel-1,rest)
implement work_clone_pins(cache) = find_work_pins(airlock_nat(MAX_REC_FUEL),cache)
fun promote_visible_view(cache: &Cache >> _,path: !Buf,stamp: EmbedSourceStamp,key: VisualKey): void = let
  val geometry=cache_view_take_at(airlock_nat(MAX_REC_FUEL),cache,path,stamp,key)
in case+ geometry of | ~None_vt() => () | ~Some_vt(snapshot) =>
  cache := CView(view_path_copy(path),stamp,EmbedViewReady(key,snapshot),cache) end
fun promote_visible_document(cache: &Cache >> _,path: !Buf,stamp: EmbedSourceStamp): void = let
  val (doc,rest)=cache_take_embed(cache,path,stamp)
  val ()=cache := rest
in case+ doc of | ~None_vt() => () | ~Some_vt(child) =>
  cache := CEmbed(view_path_copy(path),stamp,child,0,0,cache) end
fun promote_pins{n:nat} .<n>. (cache: &Cache >> _,pins: EmbedPins(n),views: bool): void =
  case+ pins of
  | ~EmbedPinsNil() => () | ~EmbedPinsCons(path,stamp,key,rest) => let
      val fresh=embedded_source_equal(stamp,embedded_source_stamp(buf_cstr(path)))
      val ()=if not(fresh) then () else if views then promote_visible_view(cache,path,stamp,key) else promote_visible_document(cache,path,stamp)
      val ()=buf_free(path)
    in promote_pins(cache,rest,views) end
implement work_promote_views(cache) = let val pins=work_clone_pins(cache)
in promote_pins(cache,pins,true) end
implement work_promote_documents(cache) = let val pins=work_clone_pins(cache)
in promote_pins(cache,pins,false) end
