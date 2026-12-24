#ifndef ANTH_POSIX_INSTANCE_LOCK_CATS
#define ANTH_POSIX_INSTANCE_LOCK_CATS

#include <stdio.h>
#include <stdlib.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/file.h>

/* Exclusive non-blocking advisory lock so only one Anthracite instance runs per config dir. */
static inline int anth_instance_lock(const char *path, int *owner_pid) {
  if (owner_pid) *owner_pid = 0;
  if (!path || !path[0]) return -2;
  int fd = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0644);
  if (fd < 0) return -2;
  if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
    int err = errno;
    if (err == EWOULDBLOCK || err == EAGAIN) {
      if (owner_pid) {
        char buf[32];
        ssize_t n = pread(fd, buf, sizeof(buf) - 1, 0);
        if (n > 0) {
          buf[n] = '\0';
          *owner_pid = atoi(buf);
        }
      }
      close(fd);
      return -1;
    }
    close(fd);
    return -2;
  }
  if (ftruncate(fd, 0) == 0) {
    char pidbuf[32];
    int n = snprintf(pidbuf, sizeof(pidbuf), "%ld\n", (long)getpid());
    if (n > 0) {
      ssize_t w = pwrite(fd, pidbuf, (size_t)n, 0);
      (void)w;
    }
  }
  return fd;
}

static inline void anth_instance_unlock(int fd) {
  if (fd >= 0) {
    flock(fd, LOCK_UN);
    close(fd);
  }
}

#endif
