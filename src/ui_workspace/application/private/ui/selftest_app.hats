(* The one App record every self-test starts from: an empty file list and tab pane, the
   default 18 px type, the sidebar open at 280, the keybindings of the configuration, and
   no closed document. A test varies only the vault, the open tabs and the view mode. *)
fun selftest_app_make(pf: !Ingress | vault: Buf, tabs: Tabs, mode: ViewMode): App_record = let
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
in
    app_record_make(
        vault,
        tabs,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        0,
        buf_make(0),
        buf_make(0),
        buf_make(0),
        18,
        18,
        mode,
        false,
        0,
        0,
        true,
        280,
        0,
        km,
        ClosedNone(),
        ingress_now(pf | )
    )
end
