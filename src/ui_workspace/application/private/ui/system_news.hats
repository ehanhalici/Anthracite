(* ---- What a system with apps tells (win/system_news.sats) ---------------------------- *)

(* The program may be ended behind the others without another word: what is only in memory goes to the disk now, the
   notes with it, so that the programs that carry them elsewhere have them too. *)
fun app_rests(pf: !Ingress | s: &App_record >> _): void = let
    val () = app_save_everything(pf | s.notice, s.tabs, s.vault)
in
    session_flush(pf | s)
end

fun app_system_news(pf: !Ingress | a: !App, news: SystemNews): void =
    case+ a of
    | @APP(s) => let
            val () = (
                case+ news of
                | ~NewsNone() => ()
                | ~NewsRest() => app_rests(pf | s)
                | ~NewsFront() => ()
                (* event_route.hats took them *)
                | ~NewsTouch(_) => ()
                | ~NewsBack() => ()
                | ~NewsEdit(_, text) => buf_free(text)
                | ~NewsFolder(path) => let
                        val () = switch_to_vault(pf | s, buffer_c_string(path))
                    in
                        buf_free(path)
                    end
            ): void
        in
            fold@(a)
        end
