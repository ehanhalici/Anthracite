#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
#include "text/bidi/bidi_probe.hats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/source/text_source.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_document.sats"
staload "data_text/bidi/bidi_line.sats"
staload "data_text/bidi/bidi_runs.sats"
staload "data_text/bidi/bidi_sequence.sats"
staload "data_text/bidi/bidi_status.sats"
staload "text/bidi/bidi_fixture.sats"

fun append_checked(b: &Buf >> Buf, value: string, size: int): void = let
    val n = airlock_int(size)
in
    if n >= 0 then
        buf_append(b, c_str_ptr(value), n)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_length")
    in
        anth_die_void()
    end
end

fun fixture(value: string): ScalarText = let
    val size = c_strlen(value)
    var source = buf_make(airlock_int(iadd(size, 1)))
    val () = append_checked(source, value, size)
    val text = bidi_fixture_text(source, 0, size)
    val () = buf_free(source)
in
    text
end

fun paragraph_checks{d:nat}(document: !BidiDocumentOf(d)): Nat = let
    val valid =
        ieq(bidi_document_count(document), 12)
            andalso ieq(probe_doc_end(document, 0), 4)
            andalso ieq(probe_doc_end(document, 4), 11)
            andalso ieq(probe_doc_end(document, 11), 12)
            andalso ieq(probe_doc_base(document, 0), 1)
            andalso ieq(probe_doc_base(document, 4), 0)
            andalso ieq(probe_doc_base(document, 11), 1)
in
    test_miss(valid)
end

fun check_paragraphs(map: !PropertyMap(2), brackets: !BidiBrackets): Nat = let
    val text = fixture("05D0 0020 000D 000A 0061 0020 2067 05D1 2069 0020 000A 05D2")
    val errors = (
        case+ bidi_document_make(map, text, brackets, AutoLtr()) of
        | ~DocumentRejected() => 1
        | ~DocumentBuilt(document) => let
                val errors: Nat = paragraph_checks(document)
                val () = bidi_document_dispose(document)
            in
                errors
            end
    ): Nat
    val () = scalar_dispose(text)
in
    errors
end

fun wrap_line{k:nat}(
    document: !BidiDocumentOf(k),
    map: !PropertyMap(2),
    text: !ScalarTextOf(k)
): Nat =
    case+ bidi_document_line(document, map, text, 0, 4) of
    | ~LineRejected() => 1
    | ~LineOrdered(order) => let
            val valid =
                ieq(bidi_order_count(order), 4)
                    andalso ieq(probe_order(order, 0), 0)
                    andalso ieq(probe_order(order, 1), 1)
                    andalso ieq(probe_order(order, 2), 2)
                    andalso ieq(probe_order(order, 3), 3)
                    andalso ieq(probe_doc_level(document, 3), 1)
            val () = bidi_order_dispose(order)
        in
            test_miss(valid)
        end

fun check_wrap(map: !PropertyMap(2), brackets: !BidiBrackets): Nat = let
    val text = fixture("0061 0020 05D0 0020 05D1 0020")
    val errors = (
        case+ bidi_document_make(map, text, brackets, AutoLtr()) of
        | ~DocumentRejected() => 1
        | ~DocumentBuilt(document) => let
                val errors: Nat = wrap_line(document, map, text)
                val () = bidi_document_dispose(document)
            in
                errors
            end
    ): Nat
    val () = scalar_dispose(text)
in
    errors
end

fun offset_line{k:nat}(
    document: !BidiDocumentOf(k),
    map: !PropertyMap(2),
    text: !ScalarTextOf(k)
): Nat =
    case+ bidi_document_line(document, map, text, 1, 6) of
    | ~LineRejected() => 1
    | ~LineOrdered(order) => let
            val valid =
                ieq(bidi_order_count(order), 5)
                    andalso ieq(probe_order(order, 0), 1)
                    andalso ieq(probe_order(order, 4), 5)
                    andalso ieq(probe_doc_level(document, 2), 2)
                    andalso ieq(probe_doc_level(document, 4), 2)
                    andalso ieq(probe_doc_level(document, 5), 2)
            val () = bidi_order_dispose(order)
        in
            test_miss(valid)
        end

fun check_offset(map: !PropertyMap(2), brackets: !BidiBrackets): Nat = let
    val text = fixture("000A 0061 0028 0062 0029 0331")
    val errors = (
        case+ bidi_document_make(map, text, brackets, ForceRtl()) of
        | ~DocumentRejected() => 1
        | ~DocumentBuilt(document) => let
                val errors: Nat = offset_line(document, map, text)
                val () = bidi_document_dispose(document)
            in
                errors
            end
    ): Nat
    val () = scalar_dispose(text)
in
    errors
end

fun empty_line{k:nat}(
    document: !BidiDocumentOf(k),
    map: !PropertyMap(2),
    text: !ScalarTextOf(k)
): Nat =
    case+ bidi_document_line(document, map, text, 0, 0) of
    | ~LineRejected() => 1
    | ~LineOrdered(order) => let
            val valid =
                ieq(bidi_document_count(document), 0) andalso ieq(bidi_order_count(order), 0)
            val () = bidi_order_dispose(order)
        in
            test_miss(valid)
        end

fun check_empty(map: !PropertyMap(2), brackets: !BidiBrackets): Nat = let
    val text = fixture("")
    val errors = (
        case+ bidi_document_make(map, text, brackets, AutoRtl()) of
        | ~DocumentRejected() => 1
        | ~DocumentBuilt(document) => let
                val errors: Nat = empty_line(document, map, text)
                val () = bidi_document_dispose(document)
            in
                errors
            end
    ): Nat
    val () = scalar_dispose(text)
in
    errors
end

(* The sequence rooted at run 0 holds the one active scalar of the first run. *)
fun root_sequence{n:nat}(runs: !BidiRunsOf(n), n: int(n)): bool =
    if n > 0 then (
        case+ bidi_runs_sequence(runs, 0) of
        | ~SequenceBroken() => false
        | ~SequenceBuilt(seq) => let
                val valid = ieq(bidi_sequence_count(seq), 1)
                val () = bidi_sequence_dispose(seq)
            in
                valid
            end
    ) else
        false

fun check_run_storage(map: !PropertyMap(2)): Nat = let
    val text = fixture("0061 202B 05D0 202C 0062")
    val [wn:int] work = bidi_make(map, text)
    val () = bidi_match_isolates(work)
    val () = bidi_explicit_levels(work, 0)
    val runs = bidi_runs_make(bidi_count(work))
    val counts = bidi_runs_build(runs, work)
    val linked = bidi_runs_link(runs, work, counts, 0)
    val valid = linked andalso root_sequence(runs, bidi_count(work))
    val () = bidi_runs_dispose(runs)
    val () = bidi_dispose(work)
    val () = scalar_dispose(text)
in
    test_miss(valid)
end

fun check_all(map: !PropertyMap(2), brackets: !BidiBrackets): Nat = let
    val before = mem_live()
    val errors: Nat =
        check_paragraphs(map, brackets)
            + check_wrap(map, brackets)
            + check_offset(map, brackets)
            + check_empty(map, brackets)
            + check_run_storage(map)
    val () = println!("event=bidi_document_conformance errors=", errors)
in
    (errors + (test_miss(ieq(before, mem_live()))))
end

fun with_brackets(map: !PropertyMap(2)): Nat =
    case+ bidi_brackets_load(text_file_read(c_argv(2))) of
    | ~BracketsRejected(error) => 1
    | ~BracketsLoaded(brackets) => let
            val errors: Nat = check_all(map, brackets)
            val () = bidi_brackets_dispose(brackets)
        in
            errors
        end

fun run(): Nat =
    case+ property_load(text_file_read(c_argv(1)), BidiProperty()) of
    | ~PropertyRejected(error) => 1
    | ~PropertyLoaded(map) => let
            val errors: Nat = with_brackets(map)
            val () = property_dispose(map)
        in
            errors
        end

implement main0() =
    if ine(c_argc(), 3) then
        exit(2)
    else if igt(run(), 0) then
        exit(1)
    else
        ()
