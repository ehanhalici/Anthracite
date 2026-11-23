#include "data_font/private/native_text_assets_internal.hats"
datatype AssetRoot = GeneratedAssetRoot | SourceAssetRoot
typedef AssetPath = @{root=AssetRoot,name=string}
fun file(kind: NativeAssetKind): AssetPath = case+ kind of
  | AssetGrapheme() => @{root=GeneratedAssetRoot(),name="unicode18.bin"}
  | AssetCategory() => @{root=GeneratedAssetRoot(),name="unicode18-category.bin"}
  | AssetIgnorable() => @{root=GeneratedAssetRoot(),name="unicode18-ignorable.bin"}
  | AssetJoining() => @{root=GeneratedAssetRoot(),name="unicode18-joining.bin"}
  | AssetNormalization() => @{root=GeneratedAssetRoot(),name="unicode18-normalization.bin"}
  | AssetModifierMarks() => @{root=GeneratedAssetRoot(),name="unicode18-modifier-mark.bin"}
  | AssetScripts() => @{root=GeneratedAssetRoot(),name="unicode18-script.bin"}
  | AssetExtensions() => @{root=GeneratedAssetRoot(),name="unicode18-script-extensions.bin"}
  | AssetBidi() => @{root=GeneratedAssetRoot(),name="unicode18-bidi.bin"}
  | AssetBrackets() => @{root=SourceAssetRoot(),name="BidiBrackets.txt"}
  | AssetMirrors() => @{root=SourceAssetRoot(),name="BidiMirroring.txt"}
  | AssetWords() => @{root=GeneratedAssetRoot(),name="unicode18-word.bin"}
  | AssetLines() => @{root=GeneratedAssetRoot(),name="unicode18-line.bin"}
  | AssetEastAsian() => @{root=GeneratedAssetRoot(),name="unicode18-east-asian.bin"}
fun copy{n,o,i,c:nat | o+i+n <= c} .<n>. (left: int(n),text: string,b: !BufN(c),index: int(i),offset: int(o)): void =
  if left = 0 then () else let val ()=bufn_set(b,offset+index,c_str_byte(text,index))
  in copy(left-1,text,b,index+1,offset) end
(* The path is root + '/' + name: the separator sits at root_size, the name starts at offset, the table is offset+size+1 long. *)
fun joined{r,s:nat}(root: string,name: string,root_size: int(r),size: int(s)): Buf =
  if root_size > 0 then let
    val b=bufn_make(root_size+1+size+1) val ()=copy(root_size,root,b,0,0)
    val ()=bufn_set(b,root_size,47) val ()=copy(size,name,b,0,root_size+1)
    val ()=bufn_set_len(b,root_size+1+size)
  in buf_index_close(b) end
  else let
    val b=bufn_make(size+1) val ()=copy(size,name,b,0,0)
    val ()=bufn_set_len(b,size)
  in buf_index_close(b) end
(* strlen never returns a negative length; a reported one is logged and answered with an empty path, which the loader rejects. *)
fun rejected(): Buf = let
  val ()=println! ("event=native_asset_path status=rejected reason=negative_length")
  val b=bufn_make(1) val ()=bufn_set_len(b,0)
in buf_index_close(b) end
implement native_asset_path(location,kind) = let val path=file(kind)
  val root: string=case+ path.root of | GeneratedAssetRoot() => location.generated | SourceAssetRoot() => location.source
  val root_size=airlock_int(c_strlen(root)) and size=airlock_int(c_strlen(path.name))
in if root_size >= 0 then (if size >= 0 then joined(root,path.name,root_size,size) else rejected()) else rejected() end
implement native_asset_error(kind) = @{asset=kind,reason=AssetData(),detail=0}
