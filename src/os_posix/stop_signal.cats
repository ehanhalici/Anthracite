#ifndef ANTH_STOP_SIGNAL_CATS
#define ANTH_STOP_SIGNAL_CATS

#include <signal.h>
#include <string.h>

static volatile sig_atomic_t anth_sig_exit = 0;

static void anth_sig_handler(int sig) {
  (void)sig;
  anth_sig_exit = 1;
}

static inline void anth_install_signals(void) {
  struct sigaction sa;
  memset(&sa, 0, sizeof sa);
  sa.sa_handler = anth_sig_handler;
  sigemptyset(&sa.sa_mask);
  sa.sa_flags = 0;
  sigaction(SIGINT, &sa, NULL);
  sigaction(SIGTERM, &sa, NULL);
  sigaction(SIGHUP, &sa, NULL);
  sigaction(SIGQUIT, &sa, NULL);
}

static inline int anth_sig_received(void) {
  return anth_sig_exit ? 1 : 0;
}

#endif
