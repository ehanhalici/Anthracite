#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"

staload "mem.sats"
staload "win/system_news.sats"

implement system_news_free(news) =
    case+ news of
    | ~NewsNone() => ()
    | ~NewsRest() => ()
    | ~NewsFront() => ()
    | ~NewsBack() => ()
    | ~NewsFolder(path) => buf_free(path)
    | ~NewsEdit(_, text) => buf_free(text)
    | ~NewsTouch(_) => ()
