#ifndef ANTH_LINUX_MACHINE_CATS
#define ANTH_LINUX_MACHINE_CATS
/* The cells of os_linux/base/machine_linux.dats and the calls it makes: one-line accessors, no loop and
 * no branch. Every index is proven in range by the ATS declaration of its accessor (machine_c.sats, machine_io_c.sats). */
#include <fcntl.h>
#include <pthread.h>
#include <sched.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>

#define ANTH_CORES 32
#define ANTH_CPU_WORDS 16       /* 1024 CPUs, the layout of the C library's cpu_set_t */
#define ANTH_CPU_SETS 8         /* scratch sets */
#define ANTH_MAX_CPUS 1024
#define ANTH_TEXT_BYTES 262144  /* what a file of /sys or /proc is read into */
#define ANTH_PATH_BYTES 1024
_Static_assert(sizeof(cpu_set_t) == ANTH_CPU_WORDS * sizeof(unsigned long long), "cpu set layout");

/* The CPUs of each core: written by the survey, before any worker runs, and only read after. */
static unsigned long long anth_core_cpus[ANTH_CORES][ANTH_CPU_WORDS];
static unsigned long long anth_cpuset[ANTH_CPU_SETS][ANTH_CPU_WORDS];
/* Ticks per CPU: [0] the kept reading, [1] the last. */
static int64_t anth_cpu_busy[2][ANTH_MAX_CPUS], anth_cpu_total[2][ANTH_MAX_CPUS];
static int64_t anth_tick_ns;
static unsigned char anth_text[ANTH_TEXT_BYTES];
static char anth_path[ANTH_PATH_BYTES];

static inline unsigned long long anth_m_core_word(int w, int i) { return (anth_core_cpus[(w)][(i)]); }
static inline void anth_m_set_core_word(int w, int i, unsigned long long v) { ((void)(anth_core_cpus[(w)][(i)] = (v))); }
static inline unsigned long long anth_m_set_word(int s, int i) { return (anth_cpuset[(s)][(i)]); }
static inline void anth_m_set_set_word(int s, int i, unsigned long long v) { ((void)(anth_cpuset[(s)][(i)] = (v))); }
static inline long anth_m_cpu_busy(int t, int c) { return ((long)anth_cpu_busy[(t)][(c)]); }
static inline void anth_m_set_cpu_busy(int t, int c, long v) { ((void)(anth_cpu_busy[(t)][(c)] = (v))); }
static inline long anth_m_cpu_total(int t, int c) { return ((long)anth_cpu_total[(t)][(c)]); }
static inline void anth_m_set_cpu_total(int t, int c, long v) { ((void)(anth_cpu_total[(t)][(c)] = (v))); }
static inline long anth_m_tick_ns(void) { return ((long)anth_tick_ns); }
static inline void anth_m_set_tick_ns(long v) { ((void)(anth_tick_ns = (v))); }
static inline int anth_m_text(int i) { return ((int)anth_text[(i)]); }
static inline void anth_m_set_path_byte(int i, int c) { ((void)(anth_path[(i)] = (char)(c))); }
static inline void anth_m_path_put(int off, const char *s) { ((void)memcpy(anth_path + (off), (s), strlen(s))); }

static inline int anth_m_open_path(void) { return open(anth_path, O_RDONLY | O_CLOEXEC); }
static inline int anth_m_read_text(int fd, int off, int n) { return ((int)read((fd), anth_text + (off), (size_t)(n))); }
static inline void anth_m_close(int fd) { ((void)close(fd)); }
static inline int anth_m_getaffinity(int s) { return sched_getaffinity(0, sizeof(cpu_set_t), (cpu_set_t *)anth_cpuset[(s)]); }
static inline int anth_m_getcpu(void) { return sched_getcpu(); }
static inline long anth_m_clk_tck(void) { return ((long)sysconf(_SC_CLK_TCK)); }
static inline long anth_m_l2_bytes(void) { return ((long)sysconf(_SC_LEVEL2_CACHE_SIZE)); }
static inline void anth_m_pin_self(int w) { ((void)pthread_setaffinity_np(pthread_self(), sizeof(cpu_set_t), (cpu_set_t *)anth_core_cpus[(w)])); }

#endif
