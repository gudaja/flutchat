// Biblioteka LD_PRELOAD do prób szyfrowania bazy (F-09), uruchamiana przez
// tool/database_cipher_fault.sh.
//
// Błędy zapisu: plik z F42_FAULT_CTL zawiera "<wzorzec> <bajty_przed_błędem> <errno> <op>",
// op to write, fsync albo rename; błąd dostaje plik, którego ścieżka zawiera wzorzec. Brak
// pliku: bez błędów. Dziennik kolejności (F42_TRACE): rename, fsync i unlink z pełnymi
// ścieżkami.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/types.h>

static long long written = 0;

static void trace(const char *op, const char *a, const char *b) {
  const char *p = getenv("F42_TRACE");
  if (!p) return;
  FILE *f = fopen(p, "a");
  if (!f) return;
  fprintf(f, "%s %s %s\n", op, a, b ? b : "-");
  fclose(f);
}

static void trace_fd(const char *op, int fd) {
  if (!getenv("F42_TRACE")) return;
  char link[64], path[4096];
  snprintf(link, sizeof link, "/proc/self/fd/%d", fd);
  ssize_t n = readlink(link, path, sizeof path - 1);
  if (n <= 0) return;
  path[n] = 0;
  trace(op, path, NULL);
}

static int ctl(char *pat, long long *after, int *err, char *op) {
  const char *p = getenv("F42_FAULT_CTL");
  if (!p) return 0;
  FILE *f = fopen(p, "r");
  if (!f) return 0;
  int n = fscanf(f, "%255s %lld %d %15s", pat, after, err, op);
  fclose(f);
  return n == 4;
}

static int fd_matches(int fd, const char *pat) {
  char link[64], path[4096];
  snprintf(link, sizeof link, "/proc/self/fd/%d", fd);
  ssize_t n = readlink(link, path, sizeof path - 1);
  if (n <= 0) return 0;
  path[n] = 0;
  return strstr(path, pat) != NULL;
}

static int should_fail(int fd, size_t count, const char *want) {
  char pat[256], op[16]; long long after; int err;
  if (!ctl(pat, &after, &err, op) || strcmp(op, want) != 0) return 0;
  if (!fd_matches(fd, pat)) return 0;
  written += count;
  if (written > after) { errno = err; return 1; }
  return 0;
}

ssize_t write(int fd, const void *buf, size_t count) {
  static ssize_t (*real)(int, const void *, size_t);
  if (!real) real = dlsym(RTLD_NEXT, "write");
  if (fd > 2 && should_fail(fd, count, "write")) return -1;
  return real(fd, buf, count);
}

ssize_t pwrite(int fd, const void *buf, size_t count, off_t off) {
  static ssize_t (*real)(int, const void *, size_t, off_t);
  if (!real) real = dlsym(RTLD_NEXT, "pwrite");
  if (should_fail(fd, count, "write")) return -1;
  return real(fd, buf, count, off);
}

ssize_t pwrite64(int fd, const void *buf, size_t count, off_t off) {
  static ssize_t (*real)(int, const void *, size_t, off_t);
  if (!real) real = dlsym(RTLD_NEXT, "pwrite64");
  if (should_fail(fd, count, "write")) return -1;
  return real(fd, buf, count, off);
}

int fsync(int fd) {
  static int (*real)(int);
  if (!real) real = dlsym(RTLD_NEXT, "fsync");
  if (should_fail(fd, 1, "fsync")) return -1;
  trace_fd("fsync", fd);
  return real(fd);
}

int fdatasync(int fd) {
  static int (*real)(int);
  if (!real) real = dlsym(RTLD_NEXT, "fdatasync");
  if (should_fail(fd, 1, "fsync")) return -1;
  trace_fd("fsync", fd);
  return real(fd);
}

int rename(const char *a, const char *b) {
  static int (*real)(const char *, const char *);
  if (!real) real = dlsym(RTLD_NEXT, "rename");
  char pat[256], op[16]; long long after; int err;
  if (ctl(pat, &after, &err, op) && strcmp(op, "rename") == 0 && strstr(a, pat)) {
    errno = err;
    return -1;
  }
  trace("rename", a, b);
  return real(a, b);
}

int renameat(int fa, const char *a, int fb, const char *b) {
  static int (*real)(int, const char *, int, const char *);
  if (!real) real = dlsym(RTLD_NEXT, "renameat");
  char pat[256], op[16]; long long after; int err;
  if (ctl(pat, &after, &err, op) && strcmp(op, "rename") == 0 && strstr(a, pat)) {
    errno = err;
    return -1;
  }
  trace("rename", a, b);
  return real(fa, a, fb, b);
}

int renameat2(int fa, const char *a, int fb, const char *b, unsigned flags) {
  static int (*real)(int, const char *, int, const char *, unsigned);
  if (!real) real = dlsym(RTLD_NEXT, "renameat2");
  char pat[256], op[16]; long long after; int err;
  if (ctl(pat, &after, &err, op) && strcmp(op, "rename") == 0 && strstr(a, pat)) {
    errno = err;
    return -1;
  }
  return real(fa, a, fb, b, flags);
}

int unlink(const char *a) {
  static int (*real)(const char *);
  if (!real) real = dlsym(RTLD_NEXT, "unlink");
  trace("unlink", a, NULL);
  return real(a);
}

int unlinkat(int fd, const char *a, int flags) {
  static int (*real)(int, const char *, int);
  if (!real) real = dlsym(RTLD_NEXT, "unlinkat");
  trace("unlink", a, NULL);
  return real(fd, a, flags);
}
