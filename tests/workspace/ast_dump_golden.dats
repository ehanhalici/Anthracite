#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/syntax/ast_dump.sats"
staload "data_ast/parser/block/blk_parse.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "ui_workspace/common/ui_common.sats"

#define DUMP_BYTES 4096
fun dump(text: string): Buf = let
    var d: Doc = doc_open()
    val () = (
        case+ strlen_of(text) of
        | ~StrlenFits(n) => doc_insert(d, c_str_ptr(text), n)
        | ~StrlenTooLong() => ()
    )
    val () = ast_parse_all(d)
    var out: Buf = buf_make(DUMP_BYTES)
    val () = ast_dump(d, out)
    val () = pending_work_publish(doc_free(d))
in
    out
end

(* Expected dumps were recorded from the recursive dump before the stackless
   walk replaced it (the ordered list cases since KOl parsing was added);
   nesting reaches four levels (table, row, cell, emphasis). *)
fun check(text: string, expected: string): int = let
    val b = dump(text)
    val ok = ieq(c_strcmp(buffer_c_string(b), expected), 0)
    val () =
        if ok then
            ()
        else
            println!("event=ast_dump_mismatch actual=", buffer_c_string(b), " expected=", expected)
    val () = buf_free(b)
in
    if ok then 0 else 1
end

implement main0() = let
    val before = mem_live()
    val errors =
        check("alpha\nbeta\n", "Para[0,5](Text[0,5]) Para[6,10](Text[6,10])")
            + check(
                "# Baslik\n\nmetin **kalin** ve [bag](hedef)\n",
                "H1[0,8](Mark[0,2] Text[2,8]) Para[10,41](Text[10,16] Bold[16,25](Mark[16,18] Text[18,23] Mark[23,25]) Text[25,29] Link[29,41](Mark[29,30] Text[30,33] Mark[33,35] LinkDest[35,40] Mark[40,41]))"
            )
            + check(
                "- a\n  - b\n    - c\n      - d\n  - e\n- f\n",
                "Ul[0,3](Li[0,3](Mark[0,2] Para[2,3](Text[2,3]))) Ul[4,9](Li[4,9](Mark[6,8] Para[8,9](Text[8,9]))) Ul[10,17](Li[10,17](Mark[14,16] Para[16,17](Text[16,17]))) Ul[18,27](Li[18,27](Mark[24,26] Para[26,27](Text[26,27]))) Ul[28,33](Li[28,33](Mark[30,32] Para[32,33](Text[32,33]))) Ul[34,37](Li[34,37](Mark[34,36] Para[36,37](Text[36,37])))"
            )
            + check(
                "> alinti\n> - liste\n>   - ic\n\n```text\nkod\n```\n",
                "Quote[0,8](Para[2,8](Text[2,8])) Quote[9,18](Para[11,18](Text[11,18])) Quote[19,27](Para[21,27](Text[21,27])) Code[29,44](Mark[29,32] Info[32,36] Raw[37,40] Mark[41,44])"
            )
            + check(
                "| a | b |\n|---|---|\n| 1 | *2* |\n",
                "Table[0,31](Row[0,9](Mark[0,1] Cell[1,4](Text[1,4]) Mark[4,5] Cell[5,8](Text[5,8]) Mark[8,9]) Delim[10,19] Row[20,31](Mark[20,21] Cell[21,24](Text[21,24]) Mark[24,25] Cell[25,30](Text[25,26] Italic[26,29](Mark[26,27] Text[27,28] Mark[28,29]) Text[29,30]) Mark[30,31]))"
            )
            + check(
                "1. bir\n2. iki\n   - [ ] gorev\n   - [x] bitti\n\n---\n\nson\n",
                "Ol[0,6](Li[0,6](Mark[0,3] Para[3,6](Text[3,6]))) Ol[7,13](Li[7,13](Mark[7,10] Para[10,13](Text[10,13]))) Ul[14,28](Li[14,28](Mark[17,19] Task[19,23] Para[23,28](Text[23,28]))) Ul[29,43](Li[29,43](Mark[32,34] Task[34,38] Para[38,43](Text[38,43]))) Hr[45,48] Para[50,53](Text[50,53])"
            )
            (* Ordered items: "." or ")" after 1 to 9 digits, then a space; not "2024.yil",
     ten digits, or a bare "1."; an empty item is allowed as for "- ". *)
            + check(
                "1. a\n10) b\n   3. [ ] c\n",
                "Ol[0,4](Li[0,4](Mark[0,3] Para[3,4](Text[3,4]))) Ol[5,10](Li[5,10](Mark[5,9] Para[9,10](Text[9,10]))) Ol[11,22](Li[11,22](Mark[14,17] Task[17,21] Para[21,22](Text[21,22])))"
            )
            + check(
                "2024.yil\n1234567890. x\n1.\n7. \n",
                "Para[0,8](Text[0,8]) Para[9,22](Text[9,22]) Para[23,25](Text[23,25]) Ol[26,29](Li[26,29](Mark[26,29]))"
            )
            (* Every body row joins the table until a blank line; a blank line is never a
     delimiter row, so "|x|" before one stays a paragraph. *)
            + check(
                "|a|b|\n|-|-|\n|1|2|\n|3|4|\n\npara\n|x|\n\ny\n",
                "Table[0,23](Row[0,5](Mark[0,1] Cell[1,2](Text[1,2]) Mark[2,3] Cell[3,4](Text[3,4]) Mark[4,5]) Delim[6,11] Row[12,17](Mark[12,13] Cell[13,14](Text[13,14]) Mark[14,15] Cell[15,16](Text[15,16]) Mark[16,17]) Row[18,23](Mark[18,19] Cell[19,20](Text[19,20]) Mark[20,21] Cell[21,22](Text[21,22]) Mark[22,23])) Para[25,29](Text[25,29]) Para[30,33](Text[30,33]) Para[35,36](Text[35,36])"
            )
            (* CommonMark: '_' does not open or close inside a word (tmp_home, paket_adi);
     '*' does (x*y*z). *)
            + check(
                "tmp_home -S paket_adi _em_ __b__ x*y*z\n",
                "Para[0,38](Text[0,22] Italic[22,26](Mark[22,23] Text[23,25] Mark[25,26]) Text[26,27] Bold[27,32](Mark[27,29] Text[29,30] Mark[30,32]) Text[32,34] Italic[34,37](Mark[34,35] Text[35,36] Mark[36,37]) Text[37,38])"
            )
            + check(
                "**kalin**, __kalin alt cizgi__, *italik*, ***kalin italik***, **a *b* c**.\n",
                "Para[0,74](Bold[0,9](Mark[0,2] Text[2,7] Mark[7,9]) Text[9,11] Bold[11,30](Mark[11,13] Text[13,28] Mark[28,30]) Text[30,32] Italic[32,40](Mark[32,33] Text[33,39] Mark[39,40]) Text[40,42] Italic[42,60](Mark[42,43] Bold[43,59](Mark[43,45] Text[45,57] Mark[57,59]) Mark[59,60]) Text[60,62] Bold[62,73](Mark[62,64] Text[64,66] Italic[66,69](Mark[66,67] Text[67,68] Mark[68,69]) Text[69,71] Mark[71,73]) Text[73,74])"
            )
            + check(
                "___x___ ve snake_case_name ve ***y**\n",
                "Para[0,36](Italic[0,7](Mark[0,1] Bold[1,6](Mark[1,3] Text[3,4] Mark[4,6]) Mark[6,7]) Text[7,30] Bold[30,36](Mark[30,32] Text[32,34] Mark[34,36]))"
            )
            + check(
                "<https://example.com> - https://otomatik.example.com son\n",
                "Para[0,56](Link[0,21](Mark[0,1] Url[1,20] Mark[20,21]) Text[21,24] Url[24,52] Text[52,56])"
            )
            + check(
                "a %%gizli%% b %%acik\n",
                "Para[0,20](Text[0,2] Comment[2,11](Mark[2,4] Raw[4,9] Mark[9,11]) Text[11,20])"
            )
            + check(
                "#etiket #ic/ice/etiket #2026yil #2026 x#a\n",
                "Para[0,41](Tag[0,7] Text[7,8] Tag[8,22] Text[22,23] Tag[23,31] Text[31,41])"
            )
            + check(
                "<u>a</u> <kbd>C</kbd> H<sub>2</sub>O x<sup>2</sup> <mark>m</mark> <span style=\"color:red\">r</span> <u>x\n",
                "Para[0,103](HtmlInline[0,8](Mark[0,3] Text[3,4] Mark[4,8]) Text[8,9] HtmlInline[9,21](Mark[9,14] Text[14,15] Mark[15,21]) Text[21,23] HtmlInline[23,35](Mark[23,28] Text[28,29] Mark[29,35]) Text[35,38] HtmlInline[38,50](Mark[38,43] Text[43,44] Mark[44,50]) Text[50,51] High[51,65](Mark[51,57] Text[57,58] Mark[58,65]) Text[65,66] HtmlInline[66,98](Mark[66,90] Text[90,91] Mark[91,98]) Text[98,103])"
            )
            + check(
                "<details><summary>Ac</summary>Gizli.</details>\n",
                "Para[0,46](HtmlInline[0,46](Mark[0,9] Mark[9,18] Text[18,20] Mark[20,30] Raw[30,36] Mark[36,46]))"
            )
            + check(
                "cumle[^1] ve ^[satir ici *a*] [^ bos] [^] ^[ ^[x\n",
                "Para[0,48](Text[0,5] FnInline[5,9](Mark[5,7] Raw[7,8] Mark[8,9]) Text[9,13] FnInline[13,29](Mark[13,15] Text[15,25] Italic[25,28](Mark[25,26] Text[26,27] Mark[27,28]) Mark[28,29]) Text[29,48])"
            )
            (* Setext: "=" is H1, "--" after a text line is H2 (the node spans both lines, the underline is its mark);
     after a blank line "---" is a rule. *)
            + check(
                "Alt baslik\n==========\n\nH2 baslik\n---\n\nmetin\n\n---\n",
                "H1[0,21](Text[0,10] Mark[11,21]) H2[23,36](Text[23,32] Mark[33,36]) Para[38,43](Text[38,43]) Hr[45,48]"
            )
            (* ">> x" and "> > x" are a quote inside a quote. *)
            + check(
                "> bir\n>> iki\n> > uc\n",
                "Quote[0,5](Para[2,5](Text[2,5])) Quote[6,12](Quote[7,12](Para[9,12](Text[9,12]))) Quote[13,19](Quote[15,19](Para[17,19](Text[17,19])))"
            )
            (* Callouts: head (marks, type, title), body paragraphs; a body line with one more marker is a nested
     quote, or a nested callout when it opens with "[!". *)
            + check(
                "> [!note] Baslik\n> govde **kalin**\n\n> [!quote]\n> alinti\n> > [!example]- ic\n> > ic govde\n> > > derin\n> sonra\n",
                "Callout[0,34](CalloutHead[2,16](Mark[2,4] Info[4,8] Mark[8,10] Text[10,16]) Para[19,34](Text[19,25] Bold[25,34](Mark[25,27] Text[27,32] Mark[32,34]))) Callout[36,107](CalloutHead[38,46](Mark[38,40] Info[40,45] Mark[45,46]) Para[49,55](Text[49,55]) Callout[56,99](CalloutHead[60,74](Mark[60,62] Info[62,69] Mark[69,72] Text[72,74]) Para[79,87](Text[79,87]) Quote[92,99](Para[94,99](Text[94,99]))) Para[102,107](Text[102,107]))"
            )
            (* "%%" alone opens a comment block ending at the next line ending in "%%": one node, a child per line. *)
            + check(
                "%%\ngizli\n\nyorum\n%%\nson\n",
                "Directive[0,18](Mark[0,2] Raw[3,8] Raw[10,15] Mark[16,18]) Para[19,22](Text[19,22])"
            )
            (* A block id alone on its line is a paragraph holding the id; "^x y" is text. *)
            + check(
                "para\n^blok-1\n\n^x y\n",
                "Para[0,4](Text[0,4]) Para[5,12](BlockId[5,12]) Para[14,18](Text[14,18])"
            )
            (* "$$" alone opens a display math block; a closed "$$ x $$" stays an inline widget. *)
            + check(
                "$$\n\\frac{a}{b}\n$$\n\n$$ x $$\n\n$$ a\nb $$\n",
                "Mathb[0,17](Mark[0,2] Raw[3,14] Mark[15,17]) Para[19,26](Mathb[19,26](Mark[19,21] Raw[21,24] Mark[24,26])) Mathb[28,37](Mark[28,30] Raw[30,32] Raw[33,35] Mark[35,37])"
            )
            (* The fence info stays in the tree (read view hides it by flag). *)
            + check(
                "```python\nx = 1\n```\n",
                "Code[0,19](Mark[0,3] Info[3,9] Raw[10,15] Mark[16,19])"
            )
    val ok = ieq(errors, 0) andalso ieq(before, mem_live())
    val () = println!("event=ast_dump_golden errors=", errors, " ok=", ok)
in
    if ok then () else exit(1)
end
