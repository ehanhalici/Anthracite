#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef AST_EXPECT_DST_INITIAL_BYTES = 256
macdef FUZZ_CHECK_EQ_BUFFER_INITIAL_BYTES = 256
macdef FUZZ_STEP_EDIT_BUFFER_INITIAL_BYTES = 4

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"
#include "foundation/doc_pixel_ops.hats"
staload "os/cstr.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/syntax/ast_dump.sats"
staload "data_ast/syntax/ast_verify.sats"
staload "data_ast/parser/block/blk_parse.sats"
staload "data_ast/selftest/ast_test.sats"

fn put_str(d: &Doc >> Doc, str: string):<1> void = let
    val n = strlen_of(str)
in
    if strlen_fits(n) then
        doc_insert(d, c_str_ptr(str), n)
    else
        ()
end

implement ast_expect(src, want, findings) = let
    var d: Doc = doc_open()
    val () = put_str(d, src)
    val () = ast_parse_all(d)
    var dst = buf_make(AST_EXPECT_DST_INITIAL_BYTES)
    val () = ast_dump(d, dst)
    val got = buf_cstr(dst)
    val eq = (c_strcmp(got, want) = 0)
    val v = ast_verify(d)
    val ok = eq andalso (v = 0)
    val () =
        if not(ok) then
            findings := AstFindingsMore(AstGoldenMissed(dst, want, v), findings)
        else
            buf_free(dst)
    val () = doc_free(d)
in
    ok
end

(* Each step moves the latest of rest in front of the ones already turned. *)
fun findings_turn{m,n:nat} .<m>. (
    rest: AstFindingsOf(m),
    turned: AstFindingsOf(n)
):<> AstFindingsOf(m + n) =
    case+ rest of
    | ~AstFindingsNone() => turned
    | ~AstFindingsMore(f, earlier) => findings_turn(earlier, AstFindingsMore(f, turned))

implement ast_findings_in_order(f) = findings_turn(f, AstFindingsNone())

(* The generator state: a number below 2^31. *)
typedef FuzzState = [n:nat | n <= I32_MAX] int(n)

(* The next state, x -> x * 1103515245 + 12345 modulo 2^31, exact in 64 bits. *)
fn fuzz_rand(s: &FuzzState >> _):<!wrt> FuzzState = let
    val x = llint_add(llint_mul(llint_of_int(s), 1103515245LL), 12345LL)
    val r = int_of_llint(llint_nmod(x, 2147483648LL))
    val () = s := r
in
    r
end

fn fuzz_check_eq{nD1,tD1:nat}(d1: !DocOf(nD1, tD1)):<1> bool = let
    var b1 = buf_make(FUZZ_CHECK_EQ_BUFFER_INITIAL_BYTES)
    val () = ast_dump(d1, b1)
    val s1 = buf_cstr(b1)
    val v1 = ast_verify(d1)
    var d2: Doc = doc_open()
    var txt = buf_make(max(16, doc_text_len(d1)))
    val () = doc_text(d1, txt)
    val () = doc_insert(d2, buf_ptr(txt), buf_len(txt))
    val () = ast_parse_all(d2)
    var b2 = buf_make(FUZZ_CHECK_EQ_BUFFER_INITIAL_BYTES)
    val () = ast_dump(d2, b2)
    val s2 = buf_cstr(b2)
    val eq = (c_strcmp(s1, s2) = 0)
    val () = buf_free(b1)
    val () = buf_free(b2)
    val () = buf_free(txt)
    val () = doc_free(d2)
in
    eq andalso (v1 = 0)
end

fn fuzz_insert_tok(d: &Doc >> Doc, k: int):<1> void =
    case+ k of
    | 0 => put_str(d, "```\nx\n```\n")
    | 1 => put_str(d, "$$x$$\n")
    | 2 => put_str(d, "---\n")
    | 3 => put_str(d, "> q\n")
    | 4 => put_str(d, "- [ ] t\n")
    | 5 => put_str(d, "|a|b|\n|-|-|\n|1|2|\n")
    | 6 => put_str(d, "[[w]] ")
    | _ => put_str(d, "**b** ")

fn fuzz_step_edit(d: &Doc >> Doc, s: &FuzzState >> _):<1> void = let
    val opk = anth_iand(fuzz_rand(s), 7)
    val len = doc_text_len(d)
in
    if ieq(opk, 0) then let
        val ch = arith_add(97, arith_nmod(fuzz_rand(s), 26))
        var b = buf_make(FUZZ_STEP_EDIT_BUFFER_INITIAL_BYTES)
        val () = buf_push(b, ch)
        val () = doc_insert_buf(d, b, 1)
        val () = buf_free(b)
    in
    end else if ieq(opk, 1) then
        fuzz_insert_tok(d, arith_nmod(fuzz_rand(s), 8))
    else if ieq(opk, 2) then (
        if len > 0 then
            doc_set_caret_move(d, arith_nmod(fuzz_rand(s), arith_add(len, 1)))
        else
            ()
    ) else if ieq(opk, 3) then
        doc_backspace(d)
    else if ieq(opk, 4) then
        put_str(d, "\n")
    else if ieq(opk, 5) then
        doc_delete(d)
    else if ieq(opk, 6) then
        put_str(d, "abc ")
    else if anth_iand(fuzz_rand(s), 1) = 0 then
        doc_undo(d)
    else
        doc_redo(d)
end

(* left = steps still to run of total (the step being run is total - left). *)
fun fuzz_loop_left{total,left:nat | left <= total} .<left>. (
    total: int(total),
    left: int(left),
    d: &Doc >> Doc,
    s: &FuzzState >> _,
    findings: &AstFindings >> _
):<1> bool =
    if left = 0 then
        true
    else let
        val () = fuzz_step_edit(d, s)
        val ok = fuzz_check_eq(d)
    in
        if not(ok) then let
            val () = findings := AstFindingsMore(AstFuzzMissed(s, total - left), findings)
        in
            false
        end else
            fuzz_loop_left(total, left - 1, d, s, findings)
    end

(* A negative step count is rejected visibly (the fuzz run fails), not run as zero steps. *)
implement ast_fuzz(seed, n, findings) =
    if n < 0 then let
        val () = findings := AstFindingsMore(AstFuzzStepsRejected(n), findings)
    in
        false
    end else let
        var s: FuzzState = (if seed = 0 then 12345 else seed)
        var d: Doc = doc_open()
        val ok = fuzz_loop_left(n, n, d, s, findings)
        val () = doc_free(d)
    in
        ok
    end

(* left = seeds still to try (20 in all); the seeds grow by 777 each, so cur_seed + 777 * left
   stays below a million. *)
fun test_fuzz_seeds_left{left:nat}{seed:nat | seed + 777 * left <= 1000000}{st:int} .<left>. (
    left: int(left),
    cur_seed: int(seed),
    steps: int(st),
    findings: &AstFindings >> _
):<1> bool =
    if left = 0 then
        true
    else let
        val ok = ast_fuzz(cur_seed, steps, findings)
    in
        if not(ok) then
            false
        else
            test_fuzz_seeds_left(left - 1, arith_add(cur_seed, 777), steps, findings)
    end

fn test_atx1(findings: &AstFindings >> _):<1> bool =
    ast_expect("# Hi", "H1[0,4](Mark[0,2] Text[2,4])", findings)

fn test_atx2(findings: &AstFindings >> _):<1> bool =
    ast_expect("## Title", "H2[0,8](Mark[0,3] Text[3,8])", findings)

fn test_hr1(findings: &AstFindings >> _):<1> bool = ast_expect("---", "Hr[0,3]", findings)

fn test_para1(findings: &AstFindings >> _):<1> bool =
    ast_expect("hello", "Para[0,5](Text[0,5])", findings)

fn test_gold_code(findings: &AstFindings >> _):<1> bool =
    ast_expect("```js\nx\n```", "Code[0,11](Mark[0,3] Info[3,5] Raw[6,7] Mark[8,11])", findings)

fn test_gold_quote(findings: &AstFindings >> _):<1> bool =
    ast_expect("> a", "Quote[0,3](Para[2,3](Text[2,3]))", findings)

fn test_gold_table(findings: &AstFindings >> _):<1> bool =
    ast_expect(
        "|a|b|\n|-|-|\n|1|2|",
        "Table[0,17](Row[0,5](Mark[0,1] Cell[1,2](Text[1,2]) Mark[2,3] Cell[3,4](Text[3,4]) Mark[4,5]) Delim[6,11] Row[12,17](Mark[12,13] Cell[13,14](Text[13,14]) Mark[14,15] Cell[15,16](Text[15,16]) Mark[16,17]))",
        findings
    )

fn test_gold_callout(findings: &AstFindings >> _):<1> bool =
    ast_expect(
        "> [!note]- T\n> body",
        "Callout[0,19](CalloutHead[2,12](Mark[2,4] Info[4,8] Mark[8,11] Text[11,12]) Para[15,19](Text[15,19]))",
        findings
    )

fn test_gold_task(findings: &AstFindings >> _):<1> bool =
    ast_expect("- [ ] x", "Ul[0,7](Li[0,7](Mark[0,2] Task[2,6] Para[6,7](Text[6,7])))", findings)

fn test_gold_bold(findings: &AstFindings >> _):<1> bool =
    ast_expect("**a**", "Para[0,5](Bold[0,5](Mark[0,2] Text[2,3] Mark[3,5]))", findings)

fn test_gold_wiki(findings: &AstFindings >> _):<1> bool =
    ast_expect(
        "[[a|b]]",
        "Para[0,7](Wiki[0,7](Mark[0,2] WikiTarget[2,3] Mark[3,4] WikiAlias[4,5] Mark[5,7]))",
        findings
    )

fn test_gold_codespan(findings: &AstFindings >> _):<1> bool =
    ast_expect("`x`", "Para[0,3](CodeSpan[0,3](Mark[0,1] Raw[1,2] Mark[2,3]))", findings)

fn test_gold_link(findings: &AstFindings >> _):<1> bool =
    ast_expect(
        "[x](y)",
        "Para[0,6](Link[0,6](Mark[0,1] Text[1,2] Mark[2,4] LinkDest[4,5] Mark[5,6]))",
        findings
    )

(* "[text][http(s)://url]": an external link like "[text](url)" (Obsidian renders it so). *)
fn test_gold_link_url_ref(findings: &AstFindings >> _):<1> bool =
    ast_expect(
        "[a][https://x.y]",
        "Para[0,16](Link[0,16](Mark[0,1] Text[1,2] Mark[2,4] LinkDest[4,15] Mark[15,16]))",
        findings
    )

(* A reference label that is not a URL keeps its plain-text reading. *)
fn test_gold_link_label_ref(findings: &AstFindings >> _):<1> bool =
    ast_expect("[a][ref]", "Para[0,8](Text[0,8])", findings)

(* A scheme with no address is not a link target: the bare-URL reading stays. *)
fn test_gold_link_scheme_only(findings: &AstFindings >> _):<1> bool =
    ast_expect("[a][https://]", "Para[0,13](Text[0,4] Url[4,13])", findings)

fn test_gold_link_url_ref_heading(findings: &AstFindings >> _):<1> bool =
    ast_expect(
        "# [a][http://x]",
        "H1[0,15](Mark[0,2] Link[2,15](Mark[2,3] Text[3,4] Mark[4,6] LinkDest[6,14] Mark[14,15]))",
        findings
    )

fn test_gold_link_url_ref_in_bold(findings: &AstFindings >> _):<1> bool =
    ast_expect(
        "**[a][https://x]**",
        "Para[0,18](Bold[0,18](Mark[0,2] Link[2,16](Mark[2,3] Text[3,4] Mark[4,6] LinkDest[6,15] Mark[15,16]) Mark[16,18]))",
        findings
    )

fn test_gold_link_url_ref_bold_text(findings: &AstFindings >> _):<1> bool =
    ast_expect(
        "[**b**][https://x]",
        "Para[0,18](Link[0,18](Mark[0,1] Bold[1,6](Mark[1,3] Text[3,4] Mark[4,6]) Mark[6,8] LinkDest[8,17] Mark[17,18]))",
        findings
    )

(* Every case runs, so each failing one is reported. *)
fn tests_link_url_ref(findings: &AstFindings >> _):<1> bool = let
    val url = test_gold_link_url_ref(findings)
    val label = test_gold_link_label_ref(findings)
    val scheme = test_gold_link_scheme_only(findings)
    val heading = test_gold_link_url_ref_heading(findings)
    val in_bold = test_gold_link_url_ref_in_bold(findings)
    val bold_text = test_gold_link_url_ref_bold_text(findings)
in
    url andalso label andalso scheme andalso heading andalso in_bold andalso bold_text
end

fn test_crlf():<1> bool = let
    var d1: Doc = doc_open()
    val () = put_str(d1, "# Hi\r\nHello\r\n")
    val () = ast_parse_all(d1)
    val v1 = ast_verify(d1)
    val ok = (v1 = 0)
    val () = doc_free(d1)
in
    ok
end

(* A negative step count is a rejection (a finding the shell logs), never a run of zero steps. *)
fn test_fuzz_rejects(findings: &AstFindings >> _):<1> bool = not(ast_fuzz(7, ~1, findings))

fn tests_basic(findings: &AstFindings >> _):<1> bool =
    test_atx1(findings)
        andalso test_atx2(findings)
        andalso test_hr1(findings)
        andalso test_para1(findings)
        andalso test_crlf()
        andalso test_fuzz_rejects(findings)

fn tests_gold(findings: &AstFindings >> _):<1> bool =
    test_gold_code(findings)
        andalso test_gold_quote(findings)
        andalso test_gold_table(findings)
        andalso test_gold_callout(findings)
        andalso test_gold_task(findings)
        andalso test_gold_bold(findings)
        andalso test_gold_wiki(findings)
        andalso test_gold_codespan(findings)
        andalso test_gold_link(findings)

implement ast_selftest() = let
    var findings: AstFindings = AstFindingsNone()
    val b_ok = tests_basic(findings)
    val g_ok = tests_gold(findings)
    val r_ok = tests_link_url_ref(findings)
    val f_ok = test_fuzz_seeds_left(20, 101, 50, findings)
    val ok = b_ok andalso g_ok andalso r_ok andalso f_ok
in
    @{passed = (if ok then 1 else 0), findings = ast_findings_in_order(findings)}
end
