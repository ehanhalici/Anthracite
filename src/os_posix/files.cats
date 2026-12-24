#ifndef ANTH_POSIX_FILES_CATS
#define ANTH_POSIX_FILES_CATS

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <dirent.h>

static inline int anth_open_read(const char *p) { return open(p, O_RDONLY); }
static inline int anth_read(int fd, void *b, int n) {
  if (fd < 0 || !b || n <= 0) return -1;
  return (int)read(fd, b, (size_t)n);
}
static inline int anth_write(int fd, const void *b, int n) {
  if (fd < 0 || !b || n <= 0) return -1;
  return (int)write(fd, b, (size_t)n);
}
static inline void anth_close(int fd) { if (fd >= 0) close(fd); }
static inline int anth_fsync(int fd) { return (fd >= 0) ? fsync(fd) : -1; }
static inline int anth_atomic_write(const char *path, const void *buf, int len) {
  if (!path || len < 0) return 0;
  char tmppath[1024];
  int n = snprintf(tmppath, sizeof(tmppath), "%s.tmp", path);
  if (n <= 0 || (size_t)n >= sizeof(tmppath)) return 0;
  int fd = open(tmppath, O_WRONLY | O_CREAT | O_TRUNC, 0644);
  if (fd < 0) return 0;
  if (len > 0) {
    int w = anth_write(fd, buf, len);
    if (w != len) {
      close(fd);
      unlink(tmppath);
      return 0;
    }
  }
  anth_fsync(fd);
  close(fd);
  if (rename(tmppath, path) != 0) {
    unlink(tmppath);
    return 0;
  }
  return 1;
}

static inline int anth_size(const char *p) {
  struct stat st;
  if (stat(p, &st) != 0) return -1;
  if (st.st_size > 0x7fffffff) return -1;
  return (int)st.st_size;
}
/* OS metadata only: the ATS caller owns comparison and cache policy. */
static inline int anth_stat_stamp(const char *path, long *seconds, int *nanoseconds,
                                 long *length, unsigned long long *device,
                                 unsigned long long *inode) {
  struct stat value;
  if (stat(path, &value) != 0) return 0;
  *seconds = (long)value.st_mtim.tv_sec;
  *nanoseconds = (int)value.st_mtim.tv_nsec;
  *length = (long)value.st_size;
  *device = (unsigned long long)value.st_dev;
  *inode = (unsigned long long)value.st_ino;
  return 1;
}
static inline int anth_isdir(const char *p) {
  struct stat st;
  if (stat(p, &st) != 0) return 0;
  return S_ISDIR(st.st_mode) ? 1 : 0;
}
static inline int anth_exists(const char *p) {
  return access(p, F_OK) == 0 ? 1 : 0;
}
static inline int anth_mkdir(const char *p) { return mkdir(p, 0755); }

/* Removes a directory tree created by anth_make_temp_dir; never follows symlinks. */
static inline void anth_remove_tree(const char *path) {
  DIR *d = opendir(path);
  if (d) {
    struct dirent *e;
    while ((e = readdir(d)) != NULL) {
      if (strcmp(e->d_name, ".") == 0 || strcmp(e->d_name, "..") == 0) continue;
      char child[4096];
      if (snprintf(child, sizeof child, "%s/%s", path, e->d_name) >= (int)sizeof child) continue;
      struct stat st;
      if (lstat(child, &st) == 0 && S_ISDIR(st.st_mode)) anth_remove_tree(child);
      else unlink(child);
    }
    closedir(d);
  }
  rmdir(path);
}

static inline int anth_copy_file(const char *src, const char *dst) {
  if (!src || !dst) return -1;
  struct stat st;
  if (lstat(src, &st) != 0 || !S_ISREG(st.st_mode)) return -1;
  int rfd = open(src, O_RDONLY);
  if (rfd < 0) return -1;
  int wfd = open(dst, O_WRONLY | O_CREAT | O_EXCL, (mode_t)(st.st_mode & 0777) | 0600);
  if (wfd < 0) { close(rfd); return -1; }
  char buf[4096];
  int ok = 0;
  for (;;) {
    ssize_t nr = read(rfd, buf, sizeof(buf));
    if (nr == 0) break;
    if (nr < 0) {
      if (errno == EINTR) continue;
      ok = -1;
      break;
    }
    ssize_t off = 0;
    while (off < nr) {
      ssize_t nw = write(wfd, buf + off, (size_t)(nr - off));
      if (nw < 0) {
        if (errno == EINTR) continue;
        ok = -1;
        break;
      }
      off += nw;
    }
    if (ok < 0) break;
  }
  close(rfd);
  if (ok == 0 && fsync(wfd) != 0) ok = -1;
  if (close(wfd) != 0) ok = -1;
  if (ok != 0) unlink(dst);
  return ok;
}

static char anth_selftest_temp_dir[64];
static inline void anth_selftest_temp_cleanup(void) {
  const char *keep = getenv("ANTHRACITE_KEEP_SELFTEST_DIR");
  if (anth_selftest_temp_dir[0] && !(keep && keep[0]))
    anth_remove_tree(anth_selftest_temp_dir);
}

/* mkdtemp creates an exclusive mode-0700 directory; no existing target is used.
   The directory is removed at process exit unless ANTHRACITE_KEEP_SELFTEST_DIR is set. */
static inline int anth_make_temp_dir(char *dst, int capacity_bytes) {
  static const char fixture_template[] = "/tmp/anthracite-selftest-XXXXXX";
  if (!dst || capacity_bytes < (int)sizeof(fixture_template)) return 0;
  memcpy(dst, fixture_template, sizeof(fixture_template));
  if (mkdtemp(dst)) {
    setenv("ANTHRACITE_CONFIG_DIR", dst, 0);
    if (!anth_selftest_temp_dir[0]) {
      memcpy(anth_selftest_temp_dir, dst, sizeof(fixture_template));
      atexit(anth_selftest_temp_cleanup);
    }
    return 1;
  }
  dst[0] = '\0';
  return 0;
}

/* The open directory, or NULL: *absent is then 1 when no directory is at the path (nothing there,
   or something else), 0 when one could not be opened (no right to it, a failed read, no descriptor
   left). Only errno tells the two apart. */
static inline void *anth_opendir(const char *path, int *absent) {
  DIR *d = opendir(path);
  *absent = (!d && (errno == ENOENT || errno == ENOTDIR)) ? 1 : 0;
  return d;
}
static inline void anth_dirclose(void *d) { if (d) closedir((DIR *)d); }
/* 1: an entry (name and isdir are written), 0: the end, -1: the read failed. readdir answers
   NULL for both of the last two; only errno, cleared before, tells them apart. */
static inline int anth_dirnext(void *d, char *name, int namemax, int *isdir) {
  if (!d) return 0;
  errno = 0;
  struct dirent *e = readdir((DIR *)d);
  if (!e) return errno == 0 ? 0 : -1;
  int i = 0;
  for (; e->d_name[i] && i + 1 < namemax; i++) name[i] = e->d_name[i];
  name[i] = 0;
  *isdir = (e->d_type == DT_DIR) ? 1 : (e->d_type == DT_UNKNOWN ? -1 : 0);
  return 1;
}

static inline int anth_cwd(char *dst, int n) {
  if (!dst || n < 2) return 0;
  return getcwd(dst, (size_t)n) ? 1 : 0;
}

#endif
