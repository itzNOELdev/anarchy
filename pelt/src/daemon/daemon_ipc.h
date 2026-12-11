#pragma once
#include <poll.h>

struct peltd_ipc;

struct peltd_ipc *peltd_ipc_new(const char *socket_path);
void peltd_ipc_free(struct peltd_ipc *ipc);
int peltd_ipc_fd(struct peltd_ipc *ipc);
void peltd_ipc_accept(struct peltd_ipc *ipc);
void peltd_ipc_poll_clients(struct peltd_ipc *ipc);
int peltd_ipc_pollfds(struct peltd_ipc *ipc, struct pollfd *fds);
