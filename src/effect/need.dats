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

implement effect_took(r) =
    case+ r of
    | ~EffectDone() => true
    | ~EffectFailed(_) => false

implement effect_free(r) =
    case+ r of
    | ~EffectDone() => ()
    | ~EffectFailed(_) => ()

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
    | StatDir() => true
    | StatFile(_) => true
    | StatFileUnsized(_) => true
    | StatMissing() => false

implement stat_is_dir(r) =
    case+ r of
    | StatDir() => true
    | StatFile(_) => false
    | StatFileUnsized(_) => false
    | StatMissing() => false

implement stat_read_free(r) =
    case+ r of
    | ~StatDir() => ()
    | ~StatFile(_) => ()
    | ~StatFileUnsized(_) => ()
    | ~StatMissing() => ()

implement dir_list_free(xs) = let
    fun walk{n:nat} .<n>. (xs: DirList(n)):<!ntm,!ref,!wrt> void =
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
    | ~DirCut(xs, _) => dir_list_free(xs)
    | ~DirMissing() => ()
    | ~DirRefused(_) => ()

implement stamped_list_free(xs) = let
    fun walk{n:nat} .<n>. (xs: StampedList(n)):<!ntm,!ref,!wrt> void =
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
        andalso a.nanoseconds = b.nanoseconds
        andalso a.length = b.length
        andalso a.device = b.device
        andalso a.inode = b.inode

implement source_stamp_same(a, b) =
    a.shadow = b.shadow
        andalso a.exists = b.exists
        andalso a.seconds = b.seconds
        andalso a.nanoseconds = b.nanoseconds
        andalso a.length = b.length
        andalso a.device = b.device
        andalso a.inode = b.inode

fn fs_op_free(fop: FsOp):<!ntm,!ref,!wrt> void =
    case+ fop of
    | ~FsMkdir(p) => buf_free(p)
    | ~FsCreateEmpty(p) => buf_free(p)
    | ~FsRename(a, b) => (buf_free(a); buf_free(b))
    | ~FsUnlink(p) => buf_free(p)
    | ~FsRmdir(p) => buf_free(p)
    | ~FsRemoveTree(p) => buf_free(p)
    | ~FsCopyFile(a, b) => (buf_free(a); buf_free(b))
    | ~FsCopyTree(a, b) => (buf_free(a); buf_free(b))

implement need_replace(n, was) =
    case+ n of
    | ~NeedWrite(_, path, text) => NeedReplace(path, was, text)

fn note_was_free(was: NoteWas):<!ntm,!ref,!wrt> void =
    case+ was of
    | ~NoteWasBytes(b) => buf_free(b)
    | ~NoteWasAbsent() => ()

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
    | ~NeedReplace(p, was, b) => (buf_free(p); note_was_free(was); buf_free(b))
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
            | ~StampedCut(xs, _) => stamped_list_free(xs)
            | ~StampedMissing() => ()
            | ~StampedRefused(_) => ()
        )
    | ~AnswerNoteBase(r) => file_read_free(r)
    | ~AnswerWrite(r) => effect_free(r)
    | ~AnswerReplace(r) => (
            case+ r of
            | ~NoteReplaceDone(_, _) => ()
            | ~NoteReplaceForeign() => ()
            | ~NoteReplaceGone() => ()
            | ~NoteReplaceFailed(_) => ()
        )
    | ~AnswerOp(r) => effect_free(r)
    | ~AnswerPause() => ()
    | ~AnswerResolve(b) => buf_free(b)
    | ~AnswerResolveCut(b, _) => buf_free(b)
    | ~AnswerResolveUntold(_) => ()
    | ~AnswerMedia(m) => (
            case+ m of
              ~Some_vt(b) => buf_free(b)
            | ~None_vt() => ()
        )
    | ~AnswerSourceFile(r, p) => (buf_free(p); file_read_free(r))

implement need_path(s) = let
    var b = buf_make(arith_add(cstr_len(s), 1))
    val () = buf_push_cstr(b, s)
    val () = buf_terminate(b)
in
    b
end

implement need_path_in(dir, name) = let
    var b = need_path(dir)
    val () = buf_push(b, CHAR_SLASH)
    val () = buf_push_cstr(b, name)
    val () = buf_terminate(b)
in
    b
end

implement need_path_of(src) = let
    var b = buf_make(arith_add(buf_len(src), 1))
    val () = buf_index_borrow(src)
    val () = buf_append_whole(b, src)
    val () = buf_unindex_borrow(src)
    val () = buf_terminate(b)
in
    b
end

implement needs_free(xs) = let
    fun walk{k:nat}{n:nat} .<n>. (xs: Needs(k, n)):<!ntm,!ref,!wrt> void =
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
    fun walk{k:nat}{n:nat} .<n>. (xs: Answers(k, n)):<!ntm,!ref,!wrt> void =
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
    fun walk{a,b:nat} .<a>. (xs: Needs(k, a), acc: Needs(k, b)):<> Needs(k, a + b) =
        case+ xs of
        | ~NeedsNil() => acc
        | ~NeedsCons(x, rest) => walk(rest, NeedsCons(x, acc))
in
    walk(xs, NeedsNil())
end

implement answers_reverse{k}{n}(xs) = let
    fun walk{a,b:nat} .<a>. (xs: Answers(k, a), acc: Answers(k, b)):<> Answers(k, a + b) =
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
    ~AnswerWrite(r) => r

implement answer_replaced(a) =
    case+ a of
    ~AnswerReplace(r) => r

implement answer_done(a) =
    case+ a of
    ~AnswerOp(r) => r

implement answer_paused(a) =
    case+ a of
    ~AnswerPause() => ()

implement answer_media(a) =
    case+ a of
    ~AnswerMedia(m) => m

implement image_signature(h) = let
    val b0 = buf_peek(h, 0)
    and b1 = buf_peek(h, 1)
    and b2 = buf_peek(h, 2)
    and b3 = buf_peek(h, 3)
in
    buf_len(h) = 4
        andalso ((b0 = 137 andalso b1 = 80 andalso b2 = 78 andalso b3 = 71)
            orelse (b0 = 255 andalso b1 = 216 andalso b2 = 255)
            orelse (b0 = 66 andalso b1 = 77))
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
