#ifndef ANTH_LINUX_FILES_CATS
#define ANTH_LINUX_FILES_CATS

#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/xattr.h>
#include <linux/stat.h>

/* glibc declares it only under _GNU_SOURCE; the declaration alone, checked by c_bindings.py. */
extern int renameat2(int, const char *, int, const char *, unsigned int);

/* Birth time through the statx system call; 0 when the path or the file system has none. */
static inline int anth_stat_birth(const char *path, long *seconds, int *nanoseconds) {
  struct statx value;
  if (syscall(SYS_statx, AT_FDCWD, path, 0, STATX_BTIME, &value) != 0) return 0;
  if (!(value.stx_mask & STATX_BTIME)) return 0;
  *seconds = (long)value.stx_btime.tv_sec;
  *nanoseconds = (int)value.stx_btime.tv_nsec;
  return 1;
}
/* The extended attribute that keeps a file's creation time across a save that replaces it:
   1 read, 0 not there (or unsupported), -1 there with another size. */
#define ANTH_BIRTH_ATTR "user.anthracite.created"
static inline int anth_birth_attr_get(const char *path, long *seconds, int *nanoseconds) {
  long record[2];
  ssize_t n = getxattr(path, ANTH_BIRTH_ATTR, record, sizeof record);
  if (n < 0) return errno == ERANGE ? -1 : 0;
  if (n != (ssize_t)sizeof record || record[1] < 0 || record[1] > 999999999) return -1;
  *seconds = record[0];
  *nanoseconds = (int)record[1];
  return 1;
}
static inline int anth_birth_attr_set(const char *path, long seconds, int nanoseconds) {
  long record[2] = { seconds, (long)nanoseconds };
  return setxattr(path, ANTH_BIRTH_ATTR, record, sizeof record, 0);
}

static inline unsigned int anth_hash_str(const char *s) {
  unsigned int h = 2166136261u;
  if (!s) return h;
  while (*s) {
    h ^= (unsigned char)(*s++);
    h *= 16777619u;
  }
  return h;
}

#define ANTH_VFS_DIR "/dev/shm/anthracite"

/* The unsaved copy's file name of p: no system call, its folder is not made. */
static inline void anth_vfs_name(const char *p, char *dst, int dstmax) {
  if (!dst || dstmax < 32) return;
  dst[0] = 0;
  if (!p || !p[0]) return;

  unsigned int h = anth_hash_str(p);
  const char *base = strrchr(p, '/');
  base = base ? base + 1 : p;

  snprintf(dst, (size_t)dstmax, "%s/%08x_%s", ANTH_VFS_DIR, h, base);
}

static inline void anth_vfs_path(const char *p, char *dst, int dstmax) {
  if (p && p[0]) {
    struct stat st;
    if (stat(ANTH_VFS_DIR, &st) != 0) {
      mkdir(ANTH_VFS_DIR, 0755);
    }
  }
  anth_vfs_name(p, dst, dstmax);
}

#endif
