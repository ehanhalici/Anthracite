%{#
#include <windows.h>
#include <winternl.h>
%}

(* The file calls of Windows, as they answer: the files_*.dats of this directory read each answer once and
   nobody else imports this face. A text goes to a call as units of 16 bits with a unit of 0 behind them
   (os_win/wide.sats wide_ptr). *)
staload "foundation/arith.sats"
staload "os_win/handle.sats"

(* Why the last call of this thread failed (winerror.h): read right after it, once, and only when it did. *)
fun os_last_error():<!wrt> uint = "mac#GetLastError"

macdef ERROR_FILE_NOT_FOUND = $extval(uint, "ERROR_FILE_NOT_FOUND")
macdef ERROR_PATH_NOT_FOUND = $extval(uint, "ERROR_PATH_NOT_FOUND")
macdef ERROR_INVALID_NAME = $extval(uint, "ERROR_INVALID_NAME")
macdef ERROR_BAD_PATHNAME = $extval(uint, "ERROR_BAD_PATHNAME")
macdef ERROR_DIRECTORY = $extval(uint, "ERROR_DIRECTORY")
macdef ERROR_ACCESS_DENIED = $extval(uint, "ERROR_ACCESS_DENIED")
macdef ERROR_SHARING_VIOLATION = $extval(uint, "ERROR_SHARING_VIOLATION")
macdef ERROR_LOCK_VIOLATION = $extval(uint, "ERROR_LOCK_VIOLATION")
macdef ERROR_INVALID_PARAMETER = $extval(uint, "ERROR_INVALID_PARAMETER")
macdef ERROR_INVALID_FUNCTION = $extval(uint, "ERROR_INVALID_FUNCTION")
macdef ERROR_NOT_SUPPORTED = $extval(uint, "ERROR_NOT_SUPPORTED")
macdef ERROR_NO_MORE_FILES = $extval(uint, "ERROR_NO_MORE_FILES")
macdef ERROR_UNABLE_TO_REMOVE_REPLACED = $extval(uint, "ERROR_UNABLE_TO_REMOVE_REPLACED")

(* ---- Open files ---- *)

(* What CreateFileW answers when it failed: not the null pointer, so it has a name of its own. *)
stacst invalid_handle:addr

macdef INVALID_HANDLE_VALUE = $extval(ptr(invalid_handle), "INVALID_HANDLE_VALUE")

(* What is asked of the file (winnt.h). *)
macdef GENERIC_READ = $extval(uint, "GENERIC_READ")
macdef GENERIC_WRITE = $extval(uint, "GENERIC_WRITE")
macdef FILE_LIST_DIRECTORY = $extval(uint, "FILE_LIST_DIRECTORY")
macdef FILE_READ_ATTRIBUTES = $extval(uint, "FILE_READ_ATTRIBUTES")
macdef FILE_WRITE_ATTRIBUTES = $extval(uint, "FILE_WRITE_ATTRIBUTES")
macdef ACCESS_DELETE = $extval(uint, "DELETE")
macdef ACCESS_SYNCHRONIZE = $extval(uint, "SYNCHRONIZE")

(* What others may do with it meanwhile. *)
macdef FILE_SHARE_READ = $extval(uint, "FILE_SHARE_READ")
macdef FILE_SHARE_WRITE = $extval(uint, "FILE_SHARE_WRITE")
macdef FILE_SHARE_DELETE = $extval(uint, "FILE_SHARE_DELETE")

macdef CREATE_NEW = $extval(uint, "CREATE_NEW")
macdef CREATE_ALWAYS = $extval(uint, "CREATE_ALWAYS")
macdef OPEN_EXISTING = $extval(uint, "OPEN_EXISTING")

macdef FILE_ATTRIBUTE_NORMAL = $extval(uint, "FILE_ATTRIBUTE_NORMAL")
macdef FILE_ATTRIBUTE_DIRECTORY = $extval(uint, "FILE_ATTRIBUTE_DIRECTORY")
macdef FILE_ATTRIBUTE_REPARSE_POINT = $extval(uint, "FILE_ATTRIBUTE_REPARSE_POINT")
(* A directory opens only with the first, a link itself only with the second. *)
macdef FILE_FLAG_BACKUP_SEMANTICS = $extval(uint, "FILE_FLAG_BACKUP_SEMANTICS")
macdef FILE_FLAG_OPEN_REPARSE_POINT = $extval(uint, "FILE_FLAG_OPEN_REPARSE_POINT")
macdef FILE_FLAG_SEQUENTIAL_SCAN = $extval(uint, "FILE_FLAG_SEQUENTIAL_SCAN")

(* Opens what the text at path names; the right to the handle comes with one, and only then. security and
   template are the_null_ptr. *)
fun os_create_file(
    path: ptr,
    access: uint,
    share: uint,
    security: ptr,
    how: uint,
    flags: uint,
    template: ptr
):<!wrt> [l:addr] (option_v(Held(l), l != invalid_handle) | ptr(l)) = "mac#CreateFileW"
(* The handle is gone whatever the answer; 0 when it was none. *)
fun os_close_handle{l:addr}(held: Held(l) | handle: ptr(l)):<!wrt> int = "mac#CloseHandle"

(* Every int below is 0 when the call failed; what a call writes is there when it did not, and only then. *)

(* The bytes moved, which may be fewer than count. overlapped is the_null_ptr: the call waits. *)
fun os_read_file{l:addr}(
    held: !Held(l) | handle: ptr(l),
    bytes: ptr,
    count: uint,
    moved: &uint? >> opt(uint, r != 0),
    overlapped: ptr
):<!wrt> #[r:int] int(r) = "mac#ReadFile"
fun os_write_file{l:addr}(
    held: !Held(l) | handle: ptr(l),
    bytes: ptr,
    count: uint,
    moved: &uint? >> opt(uint, r != 0),
    overlapped: ptr
):<!wrt> #[r:int] int(r) = "mac#WriteFile"
fun os_flush_file{l:addr}(held: !Held(l) | handle: ptr(l)):<!wrt> int = "mac#FlushFileBuffers"

(* ---- What is known of an open file ---- *)

typedef FileTime = $extype_struct "struct _FILETIME" of {
    dwLowDateTime = uint,
    dwHighDateTime = uint
}

typedef FileFacts = $extype_struct "struct _BY_HANDLE_FILE_INFORMATION" of {
    dwFileAttributes = uint,
    ftCreationTime = FileTime,
    ftLastWriteTime = FileTime,
    dwVolumeSerialNumber = uint,
    nFileSizeHigh = uint,
    nFileSizeLow = uint,
    nFileIndexHigh = uint,
    nFileIndexLow = uint
}

fun os_file_facts{l:addr}(
    held: !Held(l) | handle: ptr(l),
    facts: &FileFacts? >> opt(FileFacts, r != 0)
):<!wrt> #[r:int] int(r) = "mac#GetFileInformationByHandle"

(* The kinds of facts the calls below are asked for (minwinbase.h). *)
macdef FileAttributeTagInfo = $extval(int, "FileAttributeTagInfo")
macdef FileIdInfo = $extval(int, "FileIdInfo")
macdef FileFullDirectoryInfo = $extval(int, "FileFullDirectoryInfo")
macdef FileDispositionInfo = $extval(int, "FileDispositionInfo")
macdef FileDispositionInfoEx = $extval(int, "FileDispositionInfoEx")

(* The attributes and, for a reparse point, what it is of. *)
typedef FileTag = $extype_struct "FILE_ATTRIBUTE_TAG_INFO" of {
    FileAttributes = uint,
    ReparseTag = uint
}

fun os_file_tag{l:addr}(
    held: !Held(l) | handle: ptr(l),
    kind: int,
    tag: &FileTag? >> opt(FileTag, r != 0),
    size: uint(sizeof(FileTag))
):<!wrt> #[r:int] int(r) = "mac#GetFileInformationByHandleEx"

(* FILE_ID_INFO as the three words it is: the number of the volume and the 128 bits that name the file there. *)
typedef FileId = @[ullint][3]

stadef FILE_ID_BYTES = 24

macdef FILE_ID_BYTES = 24

fun os_file_id{l:addr}(
    held: !Held(l) | handle: ptr(l),
    kind: int,
    id: &FileId? >> opt(FileId, r != 0),
    size: uint(FILE_ID_BYTES)
):<!wrt> #[r:int] int(r) = "mac#GetFileInformationByHandleEx"

(* Sets the creation time alone: the two others are the_null_ptr. *)
fun os_set_created{l,t:addr}(
    held: !Held(l), time: !FileTime @ t | handle: ptr(l),
    created: ptr(t),
    read: ptr,
    written: ptr
):<!wrt> int = "mac#SetFileTime"

(* The one word that asks for a file's removal: 1 with FileDispositionInfo, the bits below with
   FileDispositionInfoEx (winbase.h shows them to later targets only). *)
macdef FILE_DISPOSITION_FLAG_DELETE = 1u
(* The name is gone at once, whoever has the file open. *)
macdef FILE_DISPOSITION_FLAG_POSIX_SEMANTICS = 2u

fun os_set_removed{l:addr}(
    held: !Held(l) | handle: ptr(l),
    kind: int,
    word: &uint,
    size: uint(sizeof(uint))
):<!wrt> int = "mac#SetFileInformationByHandle"

(* ---- Names ---- *)

macdef MOVEFILE_REPLACE_EXISTING = $extval(uint, "MOVEFILE_REPLACE_EXISTING")
macdef MOVEFILE_WRITE_THROUGH = $extval(uint, "MOVEFILE_WRITE_THROUGH")

fun os_move_file(from: ptr, to: ptr, flags: uint):<!wrt> int = "mac#MoveFileExW"

(* What the replaced file has beside its bytes and the replacing one cannot take is no failure. *)
macdef REPLACEFILE_IGNORE_MERGE_ERRORS = $extval(uint, "REPLACEFILE_IGNORE_MERGE_ERRORS")

(* The file at with takes the name replaced, and what had it takes the name old. A file that is at old
   already is lost: the caller names one where nothing is. The two last are the_null_ptr. *)
fun os_replace_file(
    replaced: ptr,
    with_file: ptr,
    old: ptr,
    flags: uint,
    exclude: ptr,
    reserved: ptr
):<!wrt> int = "mac#ReplaceFileW"
fun os_create_directory(path: ptr, security: ptr):<!wrt> int = "mac#CreateDirectoryW"

(* Each of the three writes a path of at most count units, the one of 0 among them, and answers how many there
   are without it; with too little room, how many there have to be; 0 when it failed. *)
fun os_full_path(path: ptr, count: uint, room: ptr, name: ptr):<!wrt> uint = "mac#GetFullPathNameW"
fun os_current_directory(count: uint, room: ptr):<!wrt> uint = "mac#GetCurrentDirectoryW"
fun os_temp_path(count: uint, room: ptr):<!wrt> uint = "mac#GetTempPathW"

(* ---- An entry of an open directory (winternl.h) ---- *)

typedef EntryName = $extype_struct "UNICODE_STRING" of {
    Length = usint,
    MaximumLength = usint,
    Buffer = ptr
}

typedef EntryAsked = $extype_struct "struct _OBJECT_ATTRIBUTES" of {
    Length = uint,
    RootDirectory = ptr,
    ObjectName = ptr,
    Attributes = uint,
    SecurityDescriptor = ptr,
    SecurityQualityOfService = ptr
}

(* Two words the system writes for itself. *)
typedef EntryAnswer = @[ullint][2]

macdef OBJ_CASE_INSENSITIVE = $extval(uint, "OBJ_CASE_INSENSITIVE")
macdef FILE_OPEN = $extval(uint, "FILE_OPEN")
macdef FILE_DIRECTORY_FILE = $extval(uint, "FILE_DIRECTORY_FILE")
macdef FILE_SYNCHRONOUS_IO_NONALERT = $extval(uint, "FILE_SYNCHRONOUS_IO_NONALERT")
macdef FILE_OPEN_FOR_BACKUP_INTENT = $extval(uint, "FILE_OPEN_FOR_BACKUP_INTENT")
macdef FILE_OPEN_REPARSE_POINT = $extval(uint, "FILE_OPEN_REPARSE_POINT")

(* Opens the entry of that name in the directory whose handle is RootDirectory. Below 0 when it did not, and
   then there is no handle. bytes, more are the_null_ptr. *)
fun os_open_entry(
    pf: !unit_v >> option_v(Held(l), r >= 0) | handle: &ptr? >> ptr(l),
    access: uint,
    asked: &EntryAsked,
    answer: &EntryAnswer >> _,
    bytes: ptr,
    attributes: uint,
    share: uint,
    how: uint,
    options: uint,
    more: ptr,
    more_size: uint
):<!wrt> #[l:addr; r:int] int(r) = "mac#NtCreateFile"
(* The same failure as GetLastError tells it. *)
fun os_error_of_status{s:int}(status: int(s)):<> uint = "mac#RtlNtStatusToDosError"

(* ---- The entries of a directory ---- *)

(* The room of the records of one call. *)
stadef DIR_ROOM_BYTES = 65536

macdef DIR_ROOM_BYTES = 65536

(* A record without its name (FILE_FULL_DIR_INFO). *)
stadef DIR_RECORD_HEAD = 68

macdef DIR_RECORD_HEAD = 68

(* What an open directory is: its handle, the lock everything else is read and written under, the records of
   the last call and where among them the listing stands. All zeros is one without a handle. *)
typedef DirHead(h:addr) = @{
    lock = ptr,
    handle = ptr(h),
    (* where the next record is, ~1 when more are to be asked for, ~2 at the end *)
    at = [a:int | ~2 <= a; a + DIR_RECORD_HEAD <= DIR_ROOM_BYTES] int(a),
    (* whether an entry was passed over: 1 for a name that is too long, 2 for one no text says *)
    passed = natLte(2)
}

typedef RoomBytes = @[byte][DIR_ROOM_BYTES]

(* The records lie behind the head, from this byte on, as the system asks for them: at a multiple of 8. *)
stadef DIR_RECORDS_AT = 32
stadef DIR_MEMORY = 65568

macdef DIR_RECORDS_AT = 32
macdef DIR_MEMORY = 65568

viewdef DirRoom(h:addr,l:addr) = @(DirHead(h) @ l, RoomBytes @ (l + DIR_RECORDS_AT * sizeof(byte)))

viewdef DirLent(l:addr) = [h:addr] (Held(h), DirRoom(h, l))

(* Memory that stays where it is, all zeros. *)
macdef LPTR = $extval(uint, "LPTR")

fun os_dir_room_new(
    flags: uint,
    size: size_t(DIR_MEMORY)
):<!wrt> [l:agez] (option_v(DirRoom(null, l), l > null) | ptr(l)) = "mac#LocalAlloc"
(* Where the memory of a room is that os_dir_room_new gave: for one that stays where it is, its own address. *)
fun os_dir_room_at(room: ptr):<!wrt> [l:agez] ptr(l) = "mac#LocalLock"
(* the_null_ptr when it is done. *)
fun os_dir_room_free{l:agz}{h:addr}(
    given: DirRoom(h, l) | room: ptr(l)
):<!wrt> ptr = "mac#LocalFree"

(* The room is given to the lock at its start, and from then on is had from it alone, by one at a time. *)
fun os_dir_lock_made{l:agz}(lent: DirLent(l) | room: ptr(l)):<!wrt> void = "mac#InitializeSRWLock"
fun os_dir_lock_take{l:agz}(room: ptr(l)):<!wrt>(DirLent(l) | void) = "mac#AcquireSRWLockExclusive"
fun os_dir_lock_give{l:agz}(
    lent: DirLent(l) | room: ptr(l)
):<!wrt> void = "mac#ReleaseSRWLockExclusive"

(* The next records into the room. *)
fun os_dir_records{h:addr}(
    held: !Held(h) | handle: ptr(h),
    kind: int,
    room: &(@[byte][DIR_ROOM_BYTES]) >> _,
    size: uint(DIR_ROOM_BYTES)
):<!wrt> int = "mac#GetFileInformationByHandleEx"

(* ---- The directory of a self test ---- *)

fun os_set_environment(name: ptr, value: ptr):<!wrt> int = "mac#SetEnvironmentVariableW"
(* What the process runs when it exits: 0 when it will. *)
fun os_atexit(f: () -<fun1> void):<!wrt> int = "mac#atexit"

(* The path of the directory to remove at exit, a C string (empty: none). A function that runs at exit is told
   nothing, so the path stands in static storage, behind a lock that is made as zeros. *)
stadef SELFTEST_PATH_BYTES = 1024

macdef SELFTEST_PATH_BYTES = 1024

typedef SelftestPath = @[byte][SELFTEST_PATH_BYTES]

(* A block of words in static storage: the lock, and from this byte on the path. *)
stadef SELFTEST_PATH_AT = 8

macdef SELFTEST_PATH_AT = 8

(* The number itself stands here: patsopt gives a C array no size by a name for it. *)
typedef SelftestBlock = @[ullint][129]

viewdef SelftestRoom(l:addr) = @(ptr @ l, SelftestPath @ (l + SELFTEST_PATH_AT * sizeof(byte)))

fun os_selftest_take{l:addr}(
    room: ptr(l)
):<!wrt>(SelftestRoom(l) | void) = "mac#AcquireSRWLockExclusive"
fun os_selftest_give{l:addr}(
    lent: SelftestRoom(l) | room: ptr(l)
):<!wrt> void = "mac#ReleaseSRWLockExclusive"
