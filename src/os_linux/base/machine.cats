#ifndef ANTH_LINUX_MACHINE_CATS
#define ANTH_LINUX_MACHINE_CATS
/* The cells of os_linux/base/machine_linux.dats: one-line accessors, no loop and no branch. Every index is
 * proven in range by the ATS declaration of its accessor (machine_c.sats). Not static: a second unit that
 * takes them in does not link. */
#include <stdint.h>

#define ANTH_CORES 32
#define ANTH_CPU_WORDS 16       /* 1024 CPUs, a bit each, as Linux lays out an affinity mask */
#define ANTH_CPU_SETS 8         /* scratch sets */
#define ANTH_MAX_CPUS 1024
#define ANTH_TEXT_BYTES 262144  /* what a file of /sys or /proc is read into */
#define ANTH_PATH_BYTES 1024

/* The CPUs of each core: written by the survey, before any worker runs, and only read after. */
unsigned long long anth_core_cpus[ANTH_CORES][ANTH_CPU_WORDS];
unsigned long long anth_cpuset[ANTH_CPU_SETS][ANTH_CPU_WORDS];
/* Ticks per CPU: [0] the kept reading, [1] the last. */
int64_t anth_cpu_busy[2][ANTH_MAX_CPUS], anth_cpu_total[2][ANTH_MAX_CPUS];
int64_t anth_tick_ns;
unsigned char anth_text[ANTH_TEXT_BYTES];
char anth_path[ANTH_PATH_BYTES];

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
/* Where a call reads a name or writes its answer. */
static inline void *anth_m_text_room(int off) { return anth_text + (off); }
static inline void *anth_m_set_room(int s) { return anth_cpuset[(s)]; }
static inline void *anth_m_core_room(int w) { return anth_core_cpus[(w)]; }

#endif
