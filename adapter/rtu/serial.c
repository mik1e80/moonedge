#ifndef _WIN32
#define _DEFAULT_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <sys/file.h>
#include <termios.h>
#include <unistd.h>
#else
#include <windows.h>
#include <wchar.h>
#endif
#include <moonbit.h>

#ifdef _WIN32
static HANDLE serial_handle(int64_t value) {
  return (HANDLE)(intptr_t)value;
}

MOONBIT_FFI_EXPORT int64_t moonedge_serial_open(
    const uint8_t *path, int32_t baud, int32_t parity, int32_t stops) {
  wchar_t device[32] = L"\\\\.\\";
  if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, (const char *)path,
                         -1, device + 4, 28) == 0) return -1;
  HANDLE handle = CreateFileW(device, GENERIC_READ | GENERIC_WRITE, 0, NULL,
                             OPEN_EXISTING, 0, NULL);
  if (handle == INVALID_HANDLE_VALUE) return -1;

  DCB state = {0};
  state.DCBlength = sizeof(state);
  if (!GetCommState(handle, &state)) goto fail;
  state.BaudRate = (DWORD)baud;
  state.ByteSize = 8;
  state.Parity = parity == 1 ? EVENPARITY : parity == 2 ? ODDPARITY : NOPARITY;
  state.StopBits = stops == 2 ? TWOSTOPBITS : ONESTOPBIT;
  state.fBinary = TRUE;
  state.fParity = parity != 0;
  state.fOutxCtsFlow = state.fOutxDsrFlow = state.fDsrSensitivity = FALSE;
  state.fOutX = state.fInX = state.fNull = state.fErrorChar = FALSE;
  state.fAbortOnError = FALSE;
  state.fDtrControl = DTR_CONTROL_DISABLE;
  state.fRtsControl = RTS_CONTROL_DISABLE;
  // Return buffered reads immediately. An eight-byte write has a finite wait.
  COMMTIMEOUTS timeouts = { MAXDWORD, 0, 0, 0, 25 };
  if (!SetCommState(handle, &state) || !SetCommTimeouts(handle, &timeouts))
    goto fail;
  return (int64_t)(intptr_t)handle;
fail:
  CloseHandle(handle);
  return -1;
}

MOONBIT_FFI_EXPORT void moonedge_serial_close(int64_t handle) {
  CloseHandle(serial_handle(handle));
}

MOONBIT_FFI_EXPORT int32_t moonedge_serial_purge(int64_t handle) {
  return PurgeComm(serial_handle(handle), PURGE_RXCLEAR) ? 0 : -1;
}

MOONBIT_FFI_EXPORT int32_t moonedge_serial_read(
    int64_t handle, uint8_t *data, int32_t length) {
  DWORD size = 0;
  return ReadFile(serial_handle(handle), data, (DWORD)length, &size, NULL)
    ? (int32_t)size : -1;
}

MOONBIT_FFI_EXPORT int32_t moonedge_serial_write(
    int64_t handle, const uint8_t *data, int32_t offset, int32_t length) {
  DWORD size = 0;
  return WriteFile(serial_handle(handle), data + offset, (DWORD)length, &size, NULL)
    ? (int32_t)size : -1;
}

#else
static speed_t serial_speed(int32_t baud) {
  switch (baud) {
    case 1200: return B1200;
    case 2400: return B2400;
    case 4800: return B4800;
    case 9600: return B9600;
    case 19200: return B19200;
    case 38400: return B38400;
    case 57600: return B57600;
    case 115200: return B115200;
    default: return 0;
  }
}

MOONBIT_FFI_EXPORT int64_t moonedge_serial_open(
    const uint8_t *path, int32_t baud, int32_t parity, int32_t stops) {
  speed_t speed = serial_speed(baud);
  if (!speed) return -1;
  int fd = open((const char *)path, O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC);
  if (fd < 0) return -1;
  struct termios state;
  if (flock(fd, LOCK_EX | LOCK_NB) || tcgetattr(fd, &state)) goto fail;
  cfmakeraw(&state);
  state.c_cflag &= ~(CSIZE | PARENB | PARODD | CSTOPB);
#ifdef CRTSCTS
  state.c_cflag &= ~CRTSCTS;
#endif
  state.c_cflag |= CS8 | CLOCAL | CREAD;
  state.c_iflag &= ~(IXON | IXOFF | IXANY | INPCK | IGNPAR);
  if (parity) {
    state.c_cflag |= PARENB;
    state.c_iflag |= INPCK | IGNPAR;
  }
  if (parity == 2) state.c_cflag |= PARODD;
  if (stops == 2) state.c_cflag |= CSTOPB;
  state.c_cc[VMIN] = 0;
  state.c_cc[VTIME] = 0;
  if (cfsetispeed(&state, speed) || cfsetospeed(&state, speed) ||
      tcsetattr(fd, TCSANOW, &state)) goto fail;
  return fd;
fail:
  close(fd);
  return -1;
}

MOONBIT_FFI_EXPORT void moonedge_serial_close(int64_t fd) {
  close((int)fd);
}

MOONBIT_FFI_EXPORT int32_t moonedge_serial_purge(int64_t fd) {
  return tcflush((int)fd, TCIFLUSH);
}

static int32_t serial_count(ssize_t n) {
  if (n >= 0) return (int32_t)n;
  return errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR ? 0 : -1;
}

MOONBIT_FFI_EXPORT int32_t moonedge_serial_read(
    int64_t fd, uint8_t *data, int32_t length) {
  return serial_count(read((int)fd, data, (size_t)length));
}

MOONBIT_FFI_EXPORT int32_t moonedge_serial_write(
    int64_t fd, const uint8_t *data, int32_t offset, int32_t length) {
  return serial_count(write((int)fd, data + offset, (size_t)length));
}
#endif
