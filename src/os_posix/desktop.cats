#ifndef ANTH_POSIX_DESKTOP_CATS
#define ANTH_POSIX_DESKTOP_CATS

#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/wait.h>

static inline int anth_fc_font(char *dst, int n) {
  if (!dst || n < 2) return 0;
  const char *cmds[] = {
    "fc-list \"DejaVu Sans Mono:style=Book\" file 2>/dev/null",
    "fc-list \"Ubuntu Mono:style=Regular\" file 2>/dev/null",
    "fc-list :mono file 2>/dev/null",
    0
  };
  int k;
  for (k = 0; cmds[k]; k++) {
    FILE *f = popen(cmds[k], "r");
    if (!f) continue;
    if (!fgets(dst, n, f)) { pclose(f); continue; }
    pclose(f);
    char *c = strchr(dst, ':');
    if (c) *c = 0;
    c = strchr(dst, '\n');
    if (c) *c = 0;
    if (dst[0]) return 1;
  }
  dst[0] = 0;
  return 0;
}

/* Font discovery is an OS boundary; parsing and owning the face are ATS2. */
static inline int anth_fc_arabic_font(char *dst, int n) {
  if (!dst || n < 2) return 0;
  dst[0] = 0;
  FILE *stream = popen("fc-match ':lang=ar' -f '%{file}' 2>/dev/null", "r");
  if (!stream) return 0;
  char *line = fgets(dst, n, stream);
  int status = pclose(stream);
  if (!line || status != 0) { dst[0] = 0; return 0; }
  return dst[0] && access(dst, F_OK) == 0;
}

static inline void anth_open_url(const char *url) {
  if (!url || !url[0]) return;
  pid_t pid = fork();
  if (pid == 0) {
    if (fork() == 0) {
      int devnull = open("/dev/null", O_RDWR);
      if (devnull >= 0) {
        dup2(devnull, STDIN_FILENO);
        dup2(devnull, STDOUT_FILENO);
        dup2(devnull, STDERR_FILENO);
        close(devnull);
      }
      execlp("xdg-open", "xdg-open", url, (char *)NULL);
      _exit(127);
    }
    _exit(0);
  }
  if (pid > 0) {
    waitpid(pid, NULL, 0);
  }
}

#endif
