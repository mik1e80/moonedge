#ifdef __linux__
#define _XOPEN_SOURCE 600
#include <errno.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#endif
#include <moonbit.h>

// Test-only virtual serial endpoint. Non-Linux runners use codec tests.
MOONBIT_FFI_EXPORT int32_t moonedge_fixture_pty_open(void) {
#ifdef __linux__
  int fd = posix_openpt(O_RDWR | O_NOCTTY | O_NONBLOCK);
  if (fd < 0) return -1;
  if (grantpt(fd) || unlockpt(fd)) {
    close(fd);
    return -1;
  }
  return fd;
#else
  return -1;
#endif
}

MOONBIT_FFI_EXPORT moonbit_bytes_t moonedge_fixture_pty_port(int32_t fd) {
#ifdef __linux__
  const char *path = ptsname(fd);
  if (path) {
    int32_t len = (int32_t)strlen(path);
    moonbit_bytes_t result = moonbit_make_bytes(len, 0);
    memcpy(result, path, (size_t)len);
    return result;
  }
#endif
  (void)fd;
  return moonbit_make_bytes(0, 0);
}

MOONBIT_FFI_EXPORT int32_t moonedge_fixture_pty_read(
    int32_t fd, uint8_t *data, int32_t size) {
#ifdef __linux__
  ssize_t n = read(fd, data, (size_t)size);
  if (n >= 0) return (int32_t)n;
  // EIO is possible until the slave side has opened.
  if (errno == EAGAIN || errno == EINTR || errno == EIO) return 0;
#else
  (void)fd; (void)data; (void)size;
#endif
  return -1;
}

MOONBIT_FFI_EXPORT int32_t moonedge_fixture_pty_write(
    int32_t fd, const uint8_t *data, int32_t size) {
#ifdef __linux__
  return (int32_t)write(fd, data, (size_t)size);
#else
  (void)fd; (void)data; (void)size;
  return -1;
#endif
}

MOONBIT_FFI_EXPORT void moonedge_fixture_pty_close(int32_t fd) {
#ifdef __linux__
  close(fd);
#else
  (void)fd;
#endif
}
