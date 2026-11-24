fun selftest_embed_navigation(pf: !Ingress | root: string): int = let
  var vault=buf_make(c_strlen(root)) val ()=buffer_append_string(vault,root)
  val path=selftest_fixture_path(root,"embed-navigation.md")
  var child=buf_make(64) val ()=buffer_append_string(child,"literal Word\n\n# Word\nbody ^abc\n")
  val length=buf_len(child) val written=ingress_write_file(pf | buf_cstr(path),child,length) val ()=buf_free(child)
  var source=buf_make(64) val ()=buffer_append_string(source,"![[embed-navigation#^abc]]\n")
  var document: Doc = doc_open() val length=buf_len(source) val ()=doc_insert_buf(document,source,length)
  val ()=doc_set_caret_move(document,0) val ()=buf_free(source)
  val tabs=TCons(document,buf_make(0),buf_make(0),0,TNil()) var target: int= ~1
  var kept: ClosedDocs=ClosedNone()
  val opened=app_wiki_open(pf | tabs,0,vault,target,kept)
  val opened_len=tabs_len(opened) val opened_caret=tabs_caret(opened,1)
  val first=ieq(target,1) andalso ieq(opened_len,2) andalso ieq(opened_caret,c_strlen("literal Word\n\n# Word\n"))
  val reused=app_wiki_open(pf | opened,0,vault,target,kept) val ()=closed_docs_free(kept)
  val reused_len=tabs_len(reused)
  val same=ieq(target,1) andalso ieq(reused_len,2)
  val ()=tabs_free(reused) val removed=ingress_unlink(pf | buf_cstr(path))
  val ()=buf_free(vault) val ()=buf_free(path)
in if first andalso same andalso written andalso removed then 1 else 0 end
