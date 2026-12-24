#ifndef ANTH_LINUX_PROCESS_CATS
#define ANTH_LINUX_PROCESS_CATS

#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>

static inline int anth_rss_kb(void) {
  FILE *f = fopen("/proc/self/status", "r");
  if (!f) return 0;
  char line[256];
  int kb = 0;
  while (fgets(line, sizeof line, f)) {
    if (strncmp(line, "VmRSS:", 6) == 0) {
      sscanf(line + 6, "%d", &kb);
      break;
    }
  }
  fclose(f);
  return kb;
}

static char anth_cmd[8192];
static int anth_cmd_ready;
static int anth_cmd_argc;
static int anth_cmd_off[64];

static inline void anth_cmd_load(void) {
  if (anth_cmd_ready) return;
  anth_cmd_ready = 1;
  anth_cmd_argc = 0;
  int fd = open("/proc/self/cmdline", O_RDONLY);
  if (fd < 0) return;
  int n = (int)read(fd, anth_cmd, sizeof anth_cmd - 1);
  close(fd);
  if (n < 0) n = 0;
  anth_cmd[n] = 0;
  int i, a = 0;
  anth_cmd_off[0] = 0;
  for (i = 0; i < n && a < 63; i++) {
    if (anth_cmd[i] == 0) {
      a++;
      anth_cmd_off[a] = i + 1;
    }
  }
  anth_cmd_argc = a;
}
static inline int anth_argc(void) { anth_cmd_load(); return anth_cmd_argc; }
static inline void *anth_argv(int i) {
  anth_cmd_load();
  if (i < 0 || i >= anth_cmd_argc) return (void *)"";
  return (void *)(anth_cmd + anth_cmd_off[i]);
}

#endif
