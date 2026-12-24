%{#
#include <fcntl.h>
#include <unistd.h>

/* The command line as it was read, and one past its last byte (0 until it is read). The room is a byte
   longer than what is ever read into it, so a NUL follows every byte. Not static: a second unit that
   takes in this face does not link. */
char anth_command_line[8192];
int anth_command_end;
static inline void anth_command_end_set(int end) { anth_command_end = end; }
static inline char *anth_command_text(int at) { return anth_command_line + at; }
%}

(* The files of /proc/self, and the room the command line stays in for the whole run: process_linux.dats
   alone imports this face. What a call writes is its own room and nothing else, so a question that makes
   it is still one (os/process.sats asks with :<!ref>). *)

macdef O_RDONLY = $extval(int, "O_RDONLY")

fun os_open_read(path: string, flags: int):<!ref> int = "mac#open"
fun os_close(fd: int):<!ref> int = "mac#close"
(* The next bytes of an open file, at most count of them: 0 at its end, below 0 when they cannot be read. *)
fun os_read_chunk{c,n:nat | n <= c}(
    fd: int,
    chunk: &(@[char][c]) >> _,
    count: size_t(n)
):<!ref> ssize_t = "mac#read"

stadef COMMAND_BYTES = 8192

abst@ype CommandRoom = $extype "void *"

macdef COMMAND_ROOM = $extval(CommandRoom, "anth_command_line")
macdef command_end_now = $extval(int, "anth_command_end")

(* The same into the room of the command line, whose last byte stays 0. *)
fun os_read_command{n:nat | n < COMMAND_BYTES}(
    fd: int,
    room: CommandRoom,
    count: size_t(n)
):<!ref> ssize_t = "mac#read"
fun os_command_end_set{e:pos | e <= COMMAND_BYTES}(
    e: int(e)
):<!ref> void = "mac#anth_command_end_set"
(* The bytes of the room from at to the next NUL: there is one, by its last byte. *)
fun os_command_text{a:nat | a < COMMAND_BYTES}(at: int(a)):<!ref> string = "mac#anth_command_text"
