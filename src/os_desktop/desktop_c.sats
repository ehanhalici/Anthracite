%{#
#include <fcntl.h>
#include <stdio.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
%}

(* The calls that start a program and read what it prints: desktop_programs.dats alone imports this face. *)

(* The running program whose output is read at l: os_pclose ends it, once. *)
absview PipeOpen(l:addr)

(* The command goes to a shell: only a text written in desktop_programs.dats may be one. *)
fun os_popen(
    command: string,
    mode: string
):<!wrt> [l:addr] (option_v(PipeOpen(l), l > null) | ptr(l)) = "mac#popen"
(* The next line, its end with it, at most n - 1 bytes of it and a NUL into the n bytes at dst; null, and
   dst as it was, when nothing more was printed. *)
fun os_fgets{l:agz}{n:pos}(
    held: !PipeOpen(l) | dst: ptr,
    n: int(n),
    f: ptr(l)
):<!wrt> Ptr0 = "mac#fgets"
(* Waits for the program: 0 when it ended well. *)
fun os_pclose{l:agz}(held: PipeOpen(l) | f: ptr(l)):<!wrt> int = "mac#pclose"

(* Whether there is a file at the C string at path. *)
macdef F_OK = $extval(int, "F_OK")

fun os_access_at(path: ptr, mode: int):<!ref> int = "mac#access"

(* 0 in the new process, its number in this one, below 0 when there is none. *)
fun os_fork():<!wrt> int = "mac#fork"
fun os_waitpid(pid: int, status: ptr, options: int):<!wrt> int = "mac#waitpid"

macdef O_RDWR = $extval(int, "O_RDWR")
macdef STDIN_FILENO = $extval(int, "STDIN_FILENO")
macdef STDOUT_FILENO = $extval(int, "STDOUT_FILENO")
macdef STDERR_FILENO = $extval(int, "STDERR_FILENO")

fun os_open_file(path: string, flags: int):<!wrt> int = "mac#open"
fun os_dup2(fd: int, over: int):<!wrt> int = "mac#dup2"
fun os_close(fd: int):<!wrt> int = "mac#close"
(* The program file of the PATH instead of this one, with two words in its command line; last is
   the_null_ptr. It comes back only when there is no such program. *)
fun os_execlp(file: string, name: string, word: string, last: ptr):<!wrt> int = "mac#execlp"
(* Ends the process at once: nothing that was set for its end runs. *)
fun os_exit_now(code: int):<!wrt> void = "mac#_exit"
