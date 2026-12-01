#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "effect/need.sats"

implement ingress_error_name(e) =
    case+ e of
    | IngressIoFailed() => "io_failed"
    | IngressMissing() => "missing"
    | IngressTooLarge() => "too_large"
    | IngressBadUtf8() => "bad_utf8"
    | IngressOutOfRange() => "out_of_range"
    | IngressMalformed() => "malformed"

implement ingress_reject(kind, e, fallback) = ingress_reject_in("", kind, e, fallback)

implement ingress_reject_in(group, name, e, fallback) =
    println!(
        "event=ingress kind=",
        group,
        name,
        " status=rejected reason=",
        ingress_error_name(e),
        " fallback=",
        fallback
    )

implement file_read_free(r) =
    case+ r of
    | ~FileBytes(b) => buf_free(b)
    | ~FileMissing() => ()
    | ~FileRejected(e) => ()

implement note_read_free(r) =
    case+ r of
    | ~NoteRead(t) => let
            val+ ~NoteText(b) = t
        in
            buf_free(b)
        end
    | ~NoteMissing() => ()
    | ~NoteRejected(e) => ()

implement stat_exists(r) =
    case+ r of
    | Stat(_, _) => true
    | StatMissing() => false
    | StatRejected(_) => true

implement stat_is_dir(r) =
    case+ r of
    | Stat(kind, _) => (
            case+ kind of
              KindDir() => true
            | KindFile() => false
        )
    | StatMissing() => false
    | StatRejected(_) => false

implement stat_size(r) =
    case+ r of
    | Stat(kind, n) => (
            case+ kind of
              KindFile() => n
            | KindDir() => 0
        )
    | StatMissing() => 0
    | StatRejected(_) => 0

implement stat_read_free(r) =
    case+ r of
    | ~Stat(_, _) => ()
    | ~StatMissing() => ()
    | ~StatRejected(_) => ()

implement dir_list_free(xs) = let
    fun walk{n:nat} .<n>. (xs: DirList(n)): void =
        case+ xs of
        | ~DirListNil() => ()
        | ~DirListCons(name, kind, rest) => let
                val () = buf_free(name)
            in
                walk(rest)
            end
in
    walk(xs)
end

implement dir_read_free(r) =
    case+ r of
    | ~DirListed(xs) => dir_list_free(xs)
    | ~DirMissing() => ()

implement stamped_list_free(xs) = let
    fun walk{n:nat} .<n>. (xs: StampedList(n)): void =
        case+ xs of
        | ~StampedNil() => ()
        | ~StampedCons(name, _, _, _, rest) => let
                val () = buf_free(name)
            in
                walk(rest)
            end
in
    walk(xs)
end

implement file_stamp_same(a, b) =
    a.seconds = b.seconds
        andalso ieq(a.nanoseconds, b.nanoseconds)
        andalso a.length = b.length
        andalso a.device = b.device
        andalso a.inode = b.inode

implement source_stamp_same(a, b) =
    a.shadow = b.shadow
        andalso a.exists = b.exists
        andalso a.seconds = b.seconds
        andalso ieq(a.nanoseconds, b.nanoseconds)
        andalso a.length = b.length
        andalso a.device = b.device
        andalso a.inode = b.inode

fun fs_op_free(fop: FsOp): void =
    case+ fop of
    | ~FsMkdir(p) => buf_free(p)
    | ~FsCreateEmpty(p) => buf_free(p)
    | ~FsRename(a, b) => (buf_free(a); buf_free(b))
    | ~FsUnlink(p) => buf_free(p)
    | ~FsRmdir(p) => buf_free(p)
    | ~FsRemoveTree(p) => buf_free(p)
    | ~FsCopyFile(a, b) => (buf_free(a); buf_free(b))
    | ~FsCopyTree(a, b) => (buf_free(a); buf_free(b))

implement need_free(n) =
    case+ n of
    | ~NeedNote(p) => buf_free(p)
    | ~NeedFile(p, _) => buf_free(p)
    | ~NeedHead(p, _) => buf_free(p)
    | ~NeedStat(p) => buf_free(p)
    | ~NeedStamp(p) => buf_free(p)
    | ~NeedSourceStamp(p) => buf_free(p)
    | ~NeedNoteState(p, _) => buf_free(p)
    | ~NeedDir(p) => buf_free(p)
    | ~NeedStampedDir(p, _) => buf_free(p)
    | ~NeedNoteBase(p) => buf_free(p)
    | ~NeedWrite(_, p, b) => (buf_free(p); buf_free(b))
    | ~NeedOp(fop) => fs_op_free(fop)
    | ~NeedPause(_) => ()
    | ~NeedResolve(v, r) => (buf_free(v); buf_free(r))
    | ~NeedMedia(v, _, r) => (buf_free(v); buf_free(r))
    | ~NeedSourceFile(p, _, _) => buf_free(p)

implement answer_free(a) =
    case+ a of
    | ~AnswerNote(r) => note_read_free(r)
    | ~AnswerFile(r) => file_read_free(r)
    | ~AnswerHead(r) => file_read_free(r)
    | ~AnswerStat(r) => stat_read_free(r)
    | ~AnswerStamp(s, p) => let
            val () = buf_free(p)
        in
            case+ s of
              ~Some_vt(_) => ()
            | ~None_vt() => ()
        end
    | ~AnswerSourceStamp(_, p) => buf_free(p)
    | ~AnswerNoteState(_) => ()
    | ~AnswerDir(r, p) => (buf_free(p); dir_read_free(r))
    | ~AnswerStampedDir(r) => (
            case+ r of
            | ~StampedListed(xs) => stamped_list_free(xs)
            | ~StampedMissing() => ()
        )
    | ~AnswerNoteBase(r) => file_read_free(r)
    | ~AnswerWrite(_) => ()
    | ~AnswerOp(_) => ()
    | ~AnswerPause() => ()
    | ~AnswerResolve(b) => buf_free(b)
    | ~AnswerMedia(m) => (
            case+ m of
              ~Some_vt(b) => buf_free(b)
            | ~None_vt() => ()
        )
    | ~AnswerSourceFile(r, p) => (buf_free(p); file_read_free(r))

implement need_path(s) = let
    var b = buf_make(iadd(c_strlen(s), 1))
    val () = buf_push_cstr_range(b, s, 0, c_strlen(s))
    val () = buf_terminate(b)
in
    b
end

implement need_path_of(src) = let
    var b = buf_make(iadd(buf_len(src), 1))
    val () = buf_append_at(b, src, 0, buf_len(src))
    val () = buf_terminate(b)
in
    b
end

implement needs_free(xs) = let
    fun walk{k:nat}{n:nat} .<n>. (xs: Needs(k, n)): void =
        case+ xs of
        | ~NeedsNil() => ()
        | ~NeedsCons(x, rest) => let
                val () = need_free(x)
            in
                walk(rest)
            end
in
    walk(xs)
end

implement answers_free(xs) = let
    fun walk{k:nat}{n:nat} .<n>. (xs: Answers(k, n)): void =
        case+ xs of
        | ~AnswersNil() => ()
        | ~AnswersCons(x, rest) => let
                val () = answer_free(x)
            in
                walk(rest)
            end
in
    walk(xs)
end

implement needs_reverse{k}{n}(xs) = let
    fun walk{a,b:nat} .<a>. (xs: Needs(k, a), acc: Needs(k, b)): Needs(k, a + b) =
        case+ xs of
        | ~NeedsNil() => acc
        | ~NeedsCons(x, rest) => walk(rest, NeedsCons(x, acc))
in
    walk(xs, NeedsNil())
end

implement answers_reverse{k}{n}(xs) = let
    fun walk{a,b:nat} .<a>. (xs: Answers(k, a), acc: Answers(k, b)): Answers(k, a + b) =
        case+ xs of
        | ~AnswersNil() => acc
        | ~AnswersCons(x, rest) => walk(rest, AnswersCons(x, acc))
in
    walk(xs, AnswersNil())
end

implement answer_note(a) =
    case+ a of
    ~AnswerNote(r) => r

implement answer_file(a) =
    case+ a of
    ~AnswerFile(r) => r

implement answer_head(a) =
    case+ a of
    ~AnswerHead(r) => r

implement answer_stat(a) =
    case+ a of
    ~AnswerStat(r) => r

implement answer_stamp(a) =
    case+ a of
    ~AnswerStamp(r, p) => let
        val () = buf_free(p)
    in
        r
    end

implement answer_source_stamp(a) =
    case+ a of
    ~AnswerSourceStamp(r, p) => let
        val () = buf_free(p)
    in
        r
    end

implement answer_note_state(a) =
    case+ a of
    ~AnswerNoteState(r) => r

implement answer_dir(a) =
    case+ a of
    ~AnswerDir(r, p) => let
        val () = buf_free(p)
    in
        r
    end

implement answer_stamped_dir(a) =
    case+ a of
    ~AnswerStampedDir(r) => r

implement answer_note_base(a) =
    case+ a of
    ~AnswerNoteBase(r) => r

implement answer_written(a) =
    case+ a of
    ~AnswerWrite(ok) => ok

implement answer_done(a) =
    case+ a of
    ~AnswerOp(ok) => ok

implement answer_paused(a) =
    case+ a of
    ~AnswerPause() => ()

implement answer_resolved(a) =
    case+ a of
    ~AnswerResolve(b) => b

implement answer_media(a) =
    case+ a of
    ~AnswerMedia(m) => m

implement image_signature(h) = let
    val b0 = buf_peek(h, 0)
    and b1 = buf_peek(h, 1)
    and b2 = buf_peek(h, 2)
    and b3 = buf_peek(h, 3)
in
    ieq(buf_len(h), 4)
        andalso ((ieq(b0, 137) andalso ieq(b1, 80) andalso ieq(b2, 78) andalso ieq(b3, 71))
            orelse (ieq(b0, 255) andalso ieq(b1, 216) andalso ieq(b2, 255))
            orelse (ieq(b0, 66) andalso ieq(b1, 77)))
end

implement answer_source_file(a) =
    case+ a of
    ~AnswerSourceFile(r, p) => let
        val () = buf_free(p)
    in
        r
    end

implement answer_stamp_at(a) =
    case+ a of
    ~AnswerStamp(r, p) => @(r, p)

implement answer_source_stamp_at(a) =
    case+ a of
    ~AnswerSourceStamp(r, p) => @(r, p)

implement answer_dir_at(a) =
    case+ a of
    ~AnswerDir(r, p) => @(r, p)

implement answer_source_file_at(a) =
    case+ a of
    ~AnswerSourceFile(r, p) => @(r, p)
