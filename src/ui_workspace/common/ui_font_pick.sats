staload "mem.sats"

(* An empty fpath (the configuration names no font) receives a path of the catalogue
   (font_list_embedded's paths, names and 16-byte meta records): the row whose path is `preferred`
   (the embedded default face), else the first row whose name holds "Regular" up to ASCII case,
   else row 0. An empty `preferred` keeps the name rule. A named font is left as it is, and an empty
   catalogue leaves fpath empty. *)
fun ui_font_fill_default(
    fpath: &Buf >> Buf,
    fnames: &Buf >> _,
    fpaths: !Buf,
    fmeta: &Buf >> _,
    fcnt: int,
    preferred: string
): void
