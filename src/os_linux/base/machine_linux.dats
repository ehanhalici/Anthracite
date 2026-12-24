(* os/machine.sats over what Linux tells: the affinity mask, the topology and cache files of
   /sys/devices/system/cpu, the cgroup's cpu.max and /proc/stat. Every CPU, set, core and buffer index
   reaching a cell is a static natural number below its table's size; an open or a read that fails reads
   as "no data", never as data. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict), and every
   + - * / % on llint that its result fits 64 bits (arith64_strict). *)
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/machine.sats"
staload "os_linux/base/machine_c.sats"
#include "foundation/checked_ix.hats"

#define CORES 32
#define CPU_WORDS 16
#define CPU_SETS 8
#define MAX_CPUS 1024
#define TEXT_BYTES 262144
#define PATH_BYTES 1024
#define DEFAULT_L2_BYTES 1048576
(* scratch sets *)
#define SET_ALLOWED 0
#define SET_SEEN 1
#define SET_MAIN_L3 2
#define SET_SIBLINGS 3
#define SET_TMP 4
(* the readings of /proc/stat *)
#define SAMPLE_PREV 0
#define SAMPLE_NOW 1

(* A worker's share of its L2 stays below 1 GiB. *)
#define SHARE_MAX 1073741824

typedef wid = CoreIndex
typedef cpu = natLt(MAX_CPUS)
typedef maybe_cpu = [i:int | i >= ~1; i < MAX_CPUS] int i
typedef setid = natLt(CPU_SETS)
(* The bytes a file holds in the text buffer, ~1 for a file that could not be opened. *)
typedef maybe_len = [i:int | i >= ~1; i <= TEXT_BYTES] int i
(* A character the parsers of the text buffer look for. *)
typedef Ascii = [c:pos | c < 128] int(c)

(* A decimal number of at most 18 digits (parse_number), and the end of a CPU range after it. *)
stadef PARSED_LIMIT = 1000000000000000000
typedef Parsed = [v:nat | v < PARSED_LIMIT] llint(v)
typedef RangeEnd = [v:nat | v < PARSED_LIMIT + 4096] llint(v)
(* The bytes of an L2 cache as read: held at 2^50 (clamp: a share is at most SHARE_MAX = 2^30
   per worker and at most MAX_CPUS = 2^10 workers share one cache, so any size from 2^50 up gives
   the same share). *)
stadef L2_BYTES_CAP = 1125899906842624

macdef L2_BYTES_CAP_VALUE = 1125899906842624LL

typedef L2Bytes = [v:pos | v <= L2_BYTES_CAP] llint(v)
(* A sum of tick differences of a core's CPUs between two /proc/stat samples, held at 2^32 ticks
   either way (clamp: 2^32 ticks of USER_HZ = 100 are 497 days between two samples; times a tick of
   at most TICK_NS_MAX nanoseconds, and twice that, it still fits 64 bits). *)
stadef TICK_SUM_CAP = 4294967296

macdef TICK_SUM_CAP_VALUE = 4294967296LL

typedef TickSum = [v:int | ~TICK_SUM_CAP <= v; v <= TICK_SUM_CAP] llint(v)

(* ---- what the kernel reports ---- *)
(* The capability to read what the kernel reports about the machine: the sysfs and procfs files
   (topology, cache sizes, the cgroup quota, /proc/stat), sysconf, the affinity mask and the CPU
   the thread runs on. A linear proof, erased at compile time: only the two entries that probe the
   machine open it (the functions of the face) and close it when they are done, and every read of
   those values asks for it, so no other code here reaches them. Each value is turned into a
   typed one where it is read (kernel_byte, read_path, kernel_cpu, kernel_ticks_per_second,
   kernel_l2_bytes; the cgroup quota once, cgroup_cpus); nothing inside checks it again. *)
dataview KernelIo =
    | KernelIoOpen of ()

prfn kernel_io_close(pf: KernelIo): void = let
    prval KernelIoOpen() = pf
in
end

local
    staload "os_linux/base/machine_io_c.sats"
in
    (* The byte at i of the text buffer (machine.cats holds unsigned bytes). *)
    fn kernel_byte{i:nat | i < TEXT_BYTES}(
        pf: !KernelIo | i: int i
    ):<!ref> [c:nat | c < 256] int(c) = let
        val c = int_word(k_text(i))
    in
        (* clamp: a C int that is no byte reads as the end of the text *)
        if c < 0 then 0 else if c < 256 then c else 0
    end

    (* What is left of an open file into the text buffer from n on: the bytes the buffer then holds.
       read(2) answers a count, 0 at the end, below 0 on an error. *)
    fun read_loop{n:nat | n <= TEXT_BYTES} .<TEXT_BYTES-n>. (
        pf: !KernelIo | fd: Nat,
        n: int n
    ):<!wrt> natLte(TEXT_BYTES) =
        if n >= TEXT_BYTES then
            n
        else let
            val answer = os_read_text(fd, k_text_room(n), i2sz(TEXT_BYTES - n))
            val got = int_word(g0int2int_ssize_int(answer))
        in
            if got <= 0 then
                n
            else if got <= TEXT_BYTES - n then
                read_loop(pf | fd, n + got)
            else
                n
        end

    (* Reads the file named by the path buffer into the text buffer: the byte
       count, or None for a file that cannot be opened (the error stays here). *)
    fn read_path(pf: !KernelIo | (*none*) ):<!wrt> maybe_len = let
        val fd = int_word(os_open_path(PATH_ROOM, g0uint_lor_uint(O_RDONLY, O_CLOEXEC)))
    in
        if fd < 0 then
            ~1
        else let
            val n = read_loop(pf | fd, 0)
            (* the bytes are here, whatever the end of the descriptor says *)
            val _ = os_close(fd)
        in
            n
        end
    end

    (* The affinity mask of the thread into set s, which is empty: true when the call succeeded. *)
    fn kernel_affinity{s:nat | s < CPU_SETS}(pf: !KernelIo | s: int s):<!wrt> bool =
        os_sched_getaffinity(SYS_sched_getaffinity, 0, CPU_MASK_BYTES, k_set_room(s)) >= 0L

    (* The thread runs on the CPUs of core w alone. *)
    fn kernel_pin(w: wid):<!wrt> void = let
        (* no error to act on: a thread that is not held to its core runs on any *)
        val _ = os_sched_setaffinity(SYS_sched_setaffinity, 0, CPU_MASK_BYTES, k_core_room(w))
    in
    end

    (* The CPU the thread runs on: ~1 when the system cannot tell, MAX_CPUS for one past the CPU
       table. *)
    fn kernel_cpu(pf: !KernelIo | (*none*) ):<!ref> [c:int | ~1 <= c; c <= MAX_CPUS] int(c) = let
        val c = int_word(os_getcpu())
    in
        if c < 0 then
            ~1
        else if c < MAX_CPUS then
            c
        else
            MAX_CPUS
    end

    fn kernel_ticks_per_second(pf: !KernelIo | (*none*) ):<!ref> I64 = os_sysconf(_SC_CLK_TCK)

    fn kernel_l2_bytes(pf: !KernelIo | (*none*) ):<!ref> I64 = os_sysconf(SC_LEVEL2_CACHE_SIZE)
end

(* An indexed int as an llint, the same value. *)
fn llint_of{v:int}(v: int(v)):<> llint(v) = g1int2int_int_llint(v)

(* ---- paths and reads ---- *)
(* The bytes of s from i on, i of them already in the path at off. *)
fun path_bytes{n:nat}{o,i:nat | i <= n; o + n < PATH_BYTES} .<n-i>. (
    off: int o,
    s: string n,
    n: int n,
    i: int i
):<!wrt> void =
    if i < n then let
        val () = k_set_path_byte(off + i, char2int0(string_get_at(s, i)))
    in
        path_bytes(off, s, n, i + 1)
    end else
        ()

(* The length is compared as the size_t it is before it becomes an int: an int index below
   PATH_BYTES, never a longer length cut to 32 bits. *)
fn path_add{o:nat | o < PATH_BYTES}(off: int o, s: string):<1> natLt(PATH_BYTES) = let
    val s1 = airlock_string(s)
    val len = string1_length(s1)
in
    if len < i2sz(PATH_BYTES) then let
        val n = sz2i(len)
    in
        if off + n < PATH_BYTES then let
            val () = path_bytes(off, s1, n, 0)
        in
            off + n
        end else
            off
    end else
        off
end

fn path_digit{o:nat | o < PATH_BYTES}(off: int o, d: natLt(10)):<!wrt> natLt(PATH_BYTES) =
    if off + 1 < PATH_BYTES then let
        val () = k_set_path_byte(off, 48 + d)
    in
        off + 1
    end else
        off

(* The digit of n at the place 1, 10, 100 or 1000. *)
fn digit_at{n:nat}{p:pos}(n: int n, place: int p):<> natLt(10) = quotient(n, place) % 10

(* The decimal digits of a CPU number, most significant first, no leading zeros. *)
fn path_add_int{o:nat | o < PATH_BYTES}{n:nat | n < MAX_CPUS}(
    off: int o,
    n: int n
):<!wrt> natLt(PATH_BYTES) =
    if n >= 1000 then
        path_digit(
            path_digit(
                path_digit(path_digit(off, digit_at(n, 1000)), digit_at(n, 100)),
                digit_at(n, 10)
            ),
            digit_at(n, 1)
        )
    else if n >= 100 then
        path_digit(path_digit(path_digit(off, digit_at(n, 100)), digit_at(n, 10)), digit_at(n, 1))
    else if n >= 10 then
        path_digit(path_digit(off, digit_at(n, 10)), digit_at(n, 1))
    else
        path_digit(off, digit_at(n, 1))

fn path_finish{o:nat | o < PATH_BYTES}(off: int o):<!wrt> void = k_set_path_byte(off, 0)

fn cpu_path(c: cpu, leaf: string):<1> void = let
    val o = path_add(0, "/sys/devices/system/cpu/cpu")
    val o = path_add_int(o, c)
    val o = path_add(o, "/")
in
    path_finish(path_add(o, leaf))
end

(* Whether the byte at i of the text is c; no byte is past its end. *)
fn text_is{n:nat | n <= TEXT_BYTES}{i:nat}(
    pf: !KernelIo | len: int n,
    i: int i,
    c: Ascii
):<!ref> bool = if i < len then kernel_byte(pf | i) = c else false

(* Whether a number starts at i. *)
fn digit_here{n:nat | n <= TEXT_BYTES}{i:nat}(pf: !KernelIo | len: int n, i: int i):<!ref> bool =
    if i < len then let
        val c = kernel_byte(pf | i)
    in
        c >= 48 andalso c <= 57
    end else
        false

(* (value, next index): decimal digits from i (none: value 0, next = i), at most 18 of them.
   place is 10 to the power of the digits read so far: the value stays below it, and a digit is
   read only while place is at most 10^17 (fewer than 18 digits read). *)
fun parse_digits
    {n:nat | n <= TEXT_BYTES}
    {i:nat | i <= n}
    {a,p:nat | a < p; p <= PARSED_LIMIT}
    .<PARSED_LIMIT-p>.
(pf: !KernelIo | len: int n, i: int i, place: llint(p), acc: llint(a)):<!ref> @(Parsed, natLte(n)) =
    if place > 100000000000000000LL then
        @(acc, i)
    else if i < len then let
        val c = kernel_byte(pf | i)
    in
        if c >= 48 then (
            if c <= 57 then
                parse_digits(pf | len, i + 1, place * 10LL, acc * 10LL + llint_of(c - 48))
            else
                @(acc, i)
        ) else
            @(acc, i)
    end else
        @(acc, i)

fn parse_number{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}(
    pf: !KernelIo | len: int n,
    i: int i
):<!ref> @(Parsed, natLte(n)) = parse_digits(pf | len, i, 1LL, 0LL)

fun skip_spaces{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    pf: !KernelIo | len: int n,
    i: int i,
    left: int k
):<!ref> natLte(n) =
    if left = 0 then
        i
    else if i < len then (
        if kernel_byte(pf | i) = 32 then
            skip_spaces(pf | len, i + 1, left - 1)
        else
            i
    ) else
        i

(* ---- CPU sets ---- *)
fn cpu_word(c: cpu):<> natLt(CPU_WORDS) = c / 64

fn cpu_bit(c: cpu):<> ullint = g0uint_lsl_ullint(g0int2uint_int_ullint(1), c % 64)

fun set_clear{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (s: setid, i: int i):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(s, i, g0int2uint_int_ullint(0))
    in
        set_clear(s, i + 1)
    end else
        ()

fn set_add(s: setid, c: cpu):<!wrt> void = let
    val i = cpu_word(c)
in
    k_set_set_word(s, i, g0uint_lor_ullint(k_set_word(s, i), cpu_bit(c)))
end

fn set_has(s: setid, c: maybe_cpu):<!wrt> bool =
    if c < 0 then
        false
    else
        g0uint_land_ullint(k_set_word(s, cpu_word(c)), cpu_bit(c)) <> g0int2uint_int_ullint(0)

(* How many of the CPUs c.. of the set s are in it, added to acc (the count so far). *)
fun set_count{c:nat | c <= MAX_CPUS}{a:nat | a <= c} .<MAX_CPUS-c>. (
    s: setid,
    c: int c,
    acc: int a
):<!wrt> natLte(MAX_CPUS) =
    if c < MAX_CPUS then (
        if set_has(s, c) then
            set_count(s, c + 1, acc + 1)
        else
            set_count(s, c + 1, acc)
    ) else
        acc

fun set_first{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (s: setid, c: int c):<!wrt> maybe_cpu =
    if c < MAX_CPUS then
        (if set_has(s, c) then c else set_first(s, c + 1))
    else
        ~1

fun set_copy{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (
    dst: setid,
    src: setid,
    i: int i
):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, k_set_word(src, i))
    in
        set_copy(dst, src, i + 1)
    end else
        ()

fun set_and{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (dst: setid, src: setid, i: int i):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, g0uint_land_ullint(k_set_word(dst, i), k_set_word(src, i)))
    in
        set_and(dst, src, i + 1)
    end else
        ()

fun set_or{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (dst: setid, src: setid, i: int i):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_set_word(dst, i, g0uint_lor_ullint(k_set_word(dst, i), k_set_word(src, i)))
    in
        set_or(dst, src, i + 1)
    end else
        ()

fun set_to_core{i:nat | i <= CPU_WORDS} .<CPU_WORDS-i>. (w: wid, src: setid, i: int i):<!wrt> void =
    if i < CPU_WORDS then let
        val () = k_set_core_word(w, i, k_set_word(src, i))
    in
        set_to_core(w, src, i + 1)
    end else
        ()

fn core_has_cpu(w: wid, c: cpu):<!ref> bool =
    g0uint_land_ullint(k_core_word(w, cpu_word(c)), cpu_bit(c)) <> g0int2uint_int_ullint(0)

fun core_first_cpu{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (w: wid, c: int c):<!ref> maybe_cpu =
    if c < MAX_CPUS then (
        if core_has_cpu(w, c) then
            c
        else
            core_first_cpu(w, c + 1)
    ) else
        ~1

(* A parsed CPU number as a CPU, ~1 past the CPU table. *)
fn clamp_cpu{v:nat | v < PARSED_LIMIT + 4096}(v: llint(v)):<> maybe_cpu =
    if v < 1024LL then int_of_llint(v) else ~1

(* left: CPUs that can still be added; clamp_cpu stops the walk at MAX_CPUS anyway. *)
fun add_range_left{k:nat}{a,b:nat | a <= PARSED_LIMIT + 4096; b < PARSED_LIMIT + 4096} .<k>. (
    left: int k,
    s: setid,
    a: llint(a),
    b: llint(b)
):<!wrt> void =
    if left = 0 then
        ()
    else if a > b then
        ()
    else let
        val c = clamp_cpu(a)
    in
        if c >= 0 then let
            val () = set_add(s, c)
        in
            add_range_left(left - 1, s, a + 1LL, b)
        end else
            ()
    end

fn add_range(s: setid, a: Parsed, b: RangeEnd):<!wrt> void = add_range_left(MAX_CPUS, s, a, b)

fn range_end{n:nat | n <= TEXT_BYTES}{j:nat | j <= n}(
    pf: !KernelIo | len: int n,
    j: int j,
    a: Parsed
):<!ref> @(Parsed, natLte(n)) =
    if j < len then (
        if kernel_byte(pf | j) = 45 then
            parse_number(pf | len, j + 1)
        else
            @(a, j)
    ) else
        @(a, j)

(* "0-5,12-17\n" into set s; the list is bounded by the text length. *)
fun parse_list{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    pf: !KernelIo | s: setid,
    len: int n,
    i: int i,
    left: int k
):<!ref,!wrt> void =
    if left = 0 then
        ()
    else if not(digit_here(pf | len, i)) then
        ()
    else let
        val @(a, j) = parse_number(pf | len, i)
        val @(b, j) = range_end(pf | len, j, a)
        val () = add_range(s, a, if b - a > 4096LL then a + 4096LL else b)
    in
        if j < len then (
            if kernel_byte(pf | j) = 44 then
                parse_list(pf | s, len, j + 1, left - 1)
            else
                ()
        ) else
            ()
    end

fn read_cpu_list(pf: !KernelIo | s: setid):<!ref,!wrt> bool = let
    val () = set_clear(s, 0)
    val len = read_path(pf | )
in
    if len >= 0 then let
        val () = parse_list(pf | s, len, 0, len)
    in
        true
    end else
        false
end

fn cpu_list(pf: !KernelIo | c: cpu, leaf: string, s: setid):<1> bool = let
    val () = cpu_path(c, leaf)
in
    read_cpu_list(pf | s)
end

(* ---- topology ---- *)
(* The unit a cache size is written in: "K" or "k", "M" or "m", anything else plain bytes. *)
datatype SizeUnit =
    | UnitByte of ()
    | UnitKiB of ()
    | UnitMiB of ()

fn size_unit{n:nat | n <= TEXT_BYTES}{i:nat}(pf: !KernelIo | len: int n, i: int i):<!ref> SizeUnit =
    if text_is(pf | len, i, 75) orelse text_is(pf | len, i, 107) then
        UnitKiB()
    else if text_is(pf | len, i, 77) orelse text_is(pf | len, i, 109) then
        UnitMiB()
    else
        UnitByte()

(* v units of unit bytes, held at L2_BYTES_CAP (clamp, see L2Bytes): units of 1, 1 KiB or 1 MiB. *)
fn l2_scaled{v:nat | v < PARSED_LIMIT}(
    v: llint(v),
    unit: SizeUnit
):<> [b:nat | b <= L2_BYTES_CAP] llint(b) =
    case+ unit of
    | UnitKiB() =>
        if v > 1099511627776LL then
            L2_BYTES_CAP_VALUE
        else
            v * 1024LL
    | UnitMiB() =>
        if v > 1073741824LL then
            L2_BYTES_CAP_VALUE
        else
            v * 1048576LL
    | UnitByte() =>
        if v > L2_BYTES_CAP_VALUE then
            L2_BYTES_CAP_VALUE
        else
            v

fn l2_size_bytes(pf: !KernelIo | c: cpu):<1> [b:nat | b <= L2_BYTES_CAP] llint(b) = let
    val () = cpu_path(c, "cache/index2/size")
    val len = read_path(pf | )
in
    if len < 0 then
        0LL
    else let
        val @(v, j) = parse_number(pf | len, 0)
    in
        l2_scaled(v, size_unit(pf | len, j))
    end
end

(* How many CPUs the sysfs list `leaf` of CPU c names: 1 when the file cannot be read. *)
fn cpus_listed(pf: !KernelIo | c: cpu, leaf: string):<1> natLte(MAX_CPUS) =
    if cpu_list(pf | c, leaf, SET_TMP) then
        set_count(SET_TMP, 0, 0)
    else
        1

(* The CPUs of an L2 per thread of a core: how many cores share it. *)
fn shared_by(sharers: natLte(MAX_CPUS), threads: natLte(MAX_CPUS)):<> natLte(MAX_CPUS) =
    if threads >= 1 then
        quotient(sharers, threads)
    else
        sharers

(* The bytes of CPU c's L2: what sysfs names, else sysconf's answer, else DEFAULT_L2_BYTES. *)
fn l2_bytes(pf: !KernelIo | c: cpu):<1> L2Bytes = let
    val sized = l2_size_bytes(pf | c)
in
    if sized > 0LL then
        sized
    else let
        val v = kernel_l2_bytes(pf | )
    in
        if v > L2_BYTES_CAP_VALUE then
            L2_BYTES_CAP_VALUE
        else if v > 0LL then
            v
        else
            llint_of(DEFAULT_L2_BYTES)
    end
end

fn at_least_one(n: natLte(MAX_CPUS)):<> [m:pos | m <= MAX_CPUS] int(m) = if n >= 1 then n else 1

(* A natural llint over a positive one: natural and at most the dividend (quotient_le). *)
fn lquotient{x:nat}{y:pos}(x: llint(x), y: llint(y)):<> [q:nat | q <= x] llint(q) = let
    prval () = quotient_le{x,y}()
in
    x / y
end

(* Bytes of L2 per worker sharing it (Intel E-core clusters share one L2). *)
fn l2_share(pf: !KernelIo | c: cpu):<1> natLte(SHARE_MAX) = let
    val bytes = l2_bytes(pf | c)
    val sharers = cpus_listed(pf | c, "cache/index2/shared_cpu_list")
    (* SMT siblings share the core's L2 but only one of them runs a worker. *)
    val threads = cpus_listed(pf | c, "topology/thread_siblings_list")
    val on_l2 = shared_by(sharers, threads)
    val share = lquotient(bytes, llint_of(at_least_one(on_l2)))
in
    if share < llint_of(SHARE_MAX) then
        int_of_llint(share)
    else
        SHARE_MAX
end

fun copy_cgroup{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{o:nat | o < PATH_BYTES}{k:nat} .<k>. (
    pf: !KernelIo | len: int n,
    i: int i,
    off: int o,
    left: int k
):<!ref,!wrt> natLt(PATH_BYTES) =
    if left = 0 then
        off
    else if i < len then let
        val c = kernel_byte(pf | i)
    in
        if c = 0 orelse c = 10 then
            off
        else if off + 1 < PATH_BYTES then let
            val () = k_set_path_byte(off, c)
        in
            copy_cgroup(pf | len, i + 1, off + 1, left - 1)
        end else
            off
    end else
        off

(* quota over period, rounded up, held at MAX_CPUS. *)
fn quota_cpus{q:nat | q < PARSED_LIMIT}{p:pos | p < PARSED_LIMIT}(
    q: llint(q),
    period: llint(p)
):<> natLte(MAX_CPUS) = let
    val cpus = lquotient(q + period - 1LL, period)
in
    if cpus > 1024LL then
        MAX_CPUS
    else
        int_of_llint(cpus)
end

(* CPUs the cgroup quota allows (cgroup v2 cpu.max "quota period"), or 0 = no limit. A quota
   above the CPU table is read as MAX_CPUS: no pool of at most CORES workers sees a difference. A
   file that names neither "max" nor a positive quota and period is no limit, rejected visibly. *)
fn cpu_quota(pf: !KernelIo | (*none*) ):<1> @(natLte(MAX_CPUS), QuotaAnswer) = let
    val qlen = read_path(pf | )
in
    if qlen < 0 then
        @(0, QuotaRead())
    else if text_is(pf | qlen, 0, 109) then
        @(0, QuotaRead())
    else let
        val @(q, j) = parse_number(pf | qlen, 0)
        val @(period, _) = parse_number(pf | qlen, skip_spaces(pf | qlen, j, 8))
    in
        if q > 0LL then (
            if period > 0LL then
                @(quota_cpus(q, period), QuotaRead())
            else
                @(0, QuotaMalformed())
        ) else
            @(0, QuotaMalformed())
    end
end

(* The one place the cgroup quota is read. *)
fn cgroup_cpus(pf: !KernelIo | (*none*) ):<1> @(natLte(MAX_CPUS), QuotaAnswer) = let
    val () = path_finish(path_add(0, "/proc/self/cgroup"))
    val len = read_path(pf | )
in
    if len < 3 then
        @(0, QuotaRead())
    else if text_is(pf | len, 0, 48)
        andalso text_is(pf | len, 1, 58)
        andalso text_is(pf | len, 2, 58)
    then let
        val o = path_add(0, "/sys/fs/cgroup")
        val o = copy_cgroup(pf | len, 3, o, len)
        val () = path_finish(path_add(o, "/cpu.max"))
    in
        cpu_quota(pf | )
    end else
        @(0, QuotaRead())
end

(* Which cores a scan visits: those in the main thread's L3 domain first, then the rest. *)
datatype ScanPass =
    | MainL3Cores of ()
    | OtherCores of ()

(* Physical cores in the affinity mask except the main thread's, cores in the
   main thread's L3 domain first; they are the cores 0, 1 .. of the face. *)
fun scan_cores{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (
    pf: !KernelIo | c: int c,
    pass: ScanPass,
    self: maybe_cpu,
    n: natLte(CORES)
):<1> natLte(CORES) =
    if c >= MAX_CPUS then
        n
    else if n >= CORES then
        n
    else if not(set_has(SET_ALLOWED, c)) orelse set_has(SET_SEEN, c) then
        scan_cores(pf | c + 1, pass, self, n)
    else if (
        case+ pass of
          MainL3Cores() => not(set_has(SET_MAIN_L3, c))
        | OtherCores() => set_has(SET_MAIN_L3, c)
    )
    then
        scan_cores(pf | c + 1, pass, self, n)
    else let
        val () =
            if cpu_list(pf | c, "topology/thread_siblings_list", SET_SIBLINGS) then
                ()
            else let
                val () = set_clear(SET_SIBLINGS, 0)
            in
                set_add(SET_SIBLINGS, c)
            end
        val () = set_and(SET_SIBLINGS, SET_ALLOWED, 0)
        val () = set_or(SET_SEEN, SET_SIBLINGS, 0)
    in
        if set_has(SET_SIBLINGS, self) then
            scan_cores(pf | c + 1, pass, self, n)
        else let
            val () = set_to_core(n, SET_SIBLINGS, 0)
        in
            scan_cores(pf | c + 1, pass, self, n + 1)
        end
    end

(* The CPU the main thread runs on: what the system answered, else the first allowed CPU. *)
fn main_cpu(pf: !KernelIo | (*none*) ):<!ref,!wrt> maybe_cpu = let
    val got = kernel_cpu(pf | )
in
    if got < 0 then
        set_first(SET_ALLOWED, 0)
    else if got < MAX_CPUS then
        got
    else
        ~1
end

fn list_cores(pf: !KernelIo | (*none*) ):<1> natLte(CORES) = let
    val () = set_clear(SET_ALLOWED, 0)
    (* A failed call leaves the set empty: no free core, so no worker. *)
    val () =
        if kernel_affinity(pf | SET_ALLOWED) then
            ()
        else
            set_clear(SET_ALLOWED, 0)
    val () = set_clear(SET_SEEN, 0)
    val self = main_cpu(pf | )
    val () =
        if self < 0 then
            set_copy(SET_MAIN_L3, SET_ALLOWED, 0)
        else if cpu_list(pf | self, "cache/index3/shared_cpu_list", SET_MAIN_L3) then
            ()
        else
            set_copy(SET_MAIN_L3, SET_ALLOWED, 0)
    val n = scan_cores(pf | 0, MainL3Cores(), self, 0)
in
    scan_cores(pf | 0, OtherCores(), self, n)
end

(* The CPU a worker's cache share is measured on: its own, else CPU 0. *)
fn cpu_or_first(core: maybe_cpu):<> cpu = if core >= 0 then core else 0

(* Nanoseconds per tick of /proc/stat: 10^9 over sysconf's ticks per second, 10^7 when it does not
   answer. *)
fn tick_ns(ticks: I64):<> TickNs =
    if ticks > 0LL then
        lquotient(1000000000LL, ticks)
    else
        10000000LL

(* ---- load ---- *)
fun clear_sample{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (c: int c):<!wrt> void =
    if c < MAX_CPUS then let
        val () = k_set_cpu_busy(SAMPLE_NOW, c, 0LL)
        val () = k_set_cpu_total(SAMPLE_NOW, c, 0LL)
    in
        clear_sample(c + 1)
    end else
        ()

fun keep_sample{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (c: int c):<!ref,!wrt> void =
    if c < MAX_CPUS then let
        val () = k_set_cpu_busy(SAMPLE_PREV, c, k_cpu_busy(SAMPLE_NOW, c))
        val () = k_set_cpu_total(SAMPLE_PREV, c, k_cpu_total(SAMPLE_NOW, c))
    in
        keep_sample(c + 1)
    end else
        ()

(* The part of tick field f that counts as busy: all of it but idle (3) and iowait (4). *)
fn busy_part(field: natLt(8), v: Parsed):<> Parsed =
    if field <> 3 andalso field <> 4 then v else 0LL

(* Eight tick fields after "cpuN": user nice system idle iowait irq softirq steal. `field` is
   how many are read, so field + left stays 8; each field is below PARSED_LIMIT, so the sums of
   the f fields read stay below f * PARSED_LIMIT. *)
fun parse_ticks
    {n:nat | n <= TEXT_BYTES}
    {i:nat | i <= n}
    {k:nat}
    {f:nat | f + k <= 8}
    {b,t:nat | b <= f * PARSED_LIMIT; t <= f * PARSED_LIMIT}
    .<k>.
(
    pf: !KernelIo | len: int n,
    i: int i,
    left: int k,
    busy: llint(b),
    total: llint(t),
    field: int f
):<!ref> [g:nat | g <= 8] [c,u:nat | c <= g * PARSED_LIMIT; u <= g * PARSED_LIMIT] @(
    int(g),
    llint(c),
    llint(u),
    natLte(n)
) =
    if left = 0 then
        @(field, busy, total, i)
    else let
        val j = skip_spaces(pf | len, i, 64)
    in
        if not(digit_here(pf | len, j)) then
            @(field, busy, total, j)
        else let
            val @(v, next) = parse_number(pf | len, j)
        in
            parse_ticks(pf | len, next, left - 1, busy + busy_part(field, v), total + v, field + 1)
        end
    end

fun skip_line{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    pf: !KernelIo | len: int n,
    i: int i,
    left: int k
):<!ref> natLte(n) =
    if left = 0 then
        i
    else if i >= len then
        i
    else if kernel_byte(pf | i) = 10 then
        i + 1
    else
        skip_line(pf | len, i + 1, left - 1)

(* The ticks of the "cpuN" row whose number starts at j; a tick sum is held at COUNT64_MAX
   (clamp: count64_of, 2^54 ticks are not reached). *)
fn read_cpu_row{n:nat | n <= TEXT_BYTES}{j:nat | j <= n}(
    pf: !KernelIo | len: int n,
    j: int j
):<!ref,!wrt> void = let
    val @(id, j) = parse_number(pf | len, j)
    val @(fields, busy, total, _) = parse_ticks(pf | len, j, 8, 0LL, 0LL, 0)
    val c = clamp_cpu(id)
in
    if fields <> 8 then
        ()
    else if c >= 0 then let
        val () = k_set_cpu_busy(SAMPLE_NOW, c, count64_of(busy))
    in
        k_set_cpu_total(SAMPLE_NOW, c, count64_of(total))
    end else
        ()
end

fun parse_stat{n:nat | n <= TEXT_BYTES}{i:nat | i <= n}{k:nat} .<k>. (
    pf: !KernelIo | len: int n,
    i: int i,
    left: int k
):<!ref,!wrt> void =
    if left = 0 then
        ()
    else if i >= len then
        ()
    else let
        val () =
            if i + 3 < len then (
                if text_is(pf | len, i, 99)
                    andalso text_is(pf | len, i + 1, 112)
                    andalso text_is(pf | len, i + 2, 117)
                    andalso digit_here(pf | len, i + 3)
                then
                    read_cpu_row(pf | len, i + 3)
                else
                    ()
            ) else
                ()
    in
        parse_stat(pf | len, skip_line(pf | len, i, len), left - 1)
    end

fn read_proc_stat(pf: !KernelIo | (*none*) ):<1> bool = let
    val () = clear_sample(0)
    val () = path_finish(path_add(0, "/proc/stat"))
    val len = read_path(pf | )
in
    if len >= 0 then let
        val () = parse_stat(pf | len, 0, len)
    in
        true
    end else
        false
end

(* acc + d, held at TICK_SUM_CAP either way (clamp, see TickSum). *)
fn tick_sum{d:int | ~COUNT64_MAX <= d; d <= COUNT64_MAX}(acc: TickSum, d: llint(d)):<> TickSum = let
    val v = acc + d
in
    if v > TICK_SUM_CAP_VALUE then
        TICK_SUM_CAP_VALUE
    else if v < 0LL - TICK_SUM_CAP_VALUE then
        0LL - TICK_SUM_CAP_VALUE
    else
        v
end

fun core_ticks{c:nat | c <= MAX_CPUS} .<MAX_CPUS-c>. (
    w: wid,
    c: int c,
    busy: TickSum,
    span: TickSum
):<!ref> @(TickSum, TickSum) =
    if c < MAX_CPUS then (
        if core_has_cpu(w, c) then
            core_ticks(
                w,
                c + 1,
                tick_sum(busy, k_cpu_busy(SAMPLE_NOW, c) - k_cpu_busy(SAMPLE_PREV, c)),
                tick_sum(span, k_cpu_total(SAMPLE_NOW, c) - k_cpu_total(SAMPLE_PREV, c))
            )
        else
            core_ticks(w, c + 1, busy, span)
    ) else
        @(busy, span)

(* ticks * tick nanoseconds, for a tick sum and a tick length within their caps: at most
   TICK_SUM_CAP * TICK_NS_MAX either way (the product lemma of foundation/arith.sats). *)
fn tick_ns_of{a,b:int | ~TICK_SUM_CAP <= a; a <= TICK_SUM_CAP; 0 <= b; b <= TICK_NS_MAX}(
    ticks: llint(a),
    tick: llint(b)
):<> [c:int | ~(TICK_SUM_CAP * TICK_NS_MAX) <= c; c <= TICK_SUM_CAP * TICK_NS_MAX] llint(c) = let
    prval pf = mul_make{a,b}()
    prval () = arith_mul_bound_lemma{TICK_SUM_CAP,TICK_NS_MAX}(pf)
in
    ticks * tick
end

(* ---- the face ---- *)
fun cores_clear{w:nat | w <= CORES} .<CORES-w>. (w: int w):<!wrt> void =
    if w < CORES then let
        val () = set_to_core(w, SET_TMP, 0)
    in
        cores_clear(w + 1)
    end else
        ()

implement machine_survey() = let
    prval pf = KernelIoOpen()
    val () = set_clear(SET_TMP, 0)
    val () = cores_clear(0)
    val cores = list_cores(pf | )
    val @(allowed, quota) = cgroup_cpus(pf | )
    val () = k_set_tick_ns(tick_ns(kernel_ticks_per_second(pf | )))
    prval () = kernel_io_close(pf)
in
    @{cores = cores, allowed = allowed, quota = quota}
end

implement machine_cache_share(i) = let
    prval pf = KernelIoOpen()
    val share = l2_share(pf | cpu_or_first(core_first_cpu(i, 0)))
    prval () = kernel_io_close(pf)
in
    share
end

implement machine_pin_self(i) =
    if core_first_cpu(i, 0) >= 0 then
        kernel_pin(i)
    else
        ()

implement machine_load_read() = let
    prval pf = KernelIoOpen()
    val ok = read_proc_stat(pf | )
    prval () = kernel_io_close(pf)
in
    ok
end

implement machine_core_load(i) = let
    val tick = k_tick_ns()
    val @(busy, span) = core_ticks(i, 0, 0LL, 0LL)
in
    @(tick_ns_of(busy, tick), tick_ns_of(span, tick))
end

implement machine_load_keep() = keep_sample(0)
