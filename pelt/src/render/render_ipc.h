#pragma once
#include <poll.h>
#include <stdbool.h>

struct pelt_render_ipc;

struct pelt_render_ipc *pelt_render_ipc_new(const char *socket_path);
void pelt_render_ipc_free(struct pelt_render_ipc *ipc);
int pelt_render_ipc_fd(struct pelt_render_ipc *ipc);
void pelt_render_ipc_accept(struct pelt_render_ipc *ipc);
void pelt_render_ipc_poll_clients(struct pelt_render_ipc *ipc);
int pelt_render_ipc_pollfds(struct pelt_render_ipc *ipc, struct pollfd *fds);
void pelt_render_ipc_poll_still(struct pelt_render_ipc *ipc);
/* False when an in-flight decode or resource failure requires a later retry. */
bool pelt_render_ipc_reload_still(struct pelt_render_ipc *ipc);
