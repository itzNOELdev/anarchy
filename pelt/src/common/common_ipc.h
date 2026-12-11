#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <poll.h>
#include <stdint.h>

#define PELT_IPC_MAX_LINE 65536
#define PELT_IPC_VERSION 1
#define PELT_IPC_MAX_CLIENTS 16
#define PELT_IPC_CLIENT_IDLE_MS 120000
#define PELT_STILL_TIMEOUT_MS 30000

/* Shared, bounded JSON-line transport for the daemon and renderer. */
struct pelt_ipc_client {
    int fd;
    uint64_t generation;
    char buf[PELT_IPC_MAX_LINE];
    size_t len;
    int64_t active_ms;
    int64_t request_ms;
    char *output;
    size_t output_len;
    size_t output_sent;
};

typedef void (*pelt_ipc_handler)(void *context, struct pelt_ipc_client *client, const char *line);
int64_t pelt_ipc_now_ms(void);
void pelt_ipc_client_open(struct pelt_ipc_client *c, int fd);
void pelt_ipc_client_close(struct pelt_ipc_client *c);
short pelt_ipc_client_events(const struct pelt_ipc_client *c);
void pelt_ipc_client_send(struct pelt_ipc_client *c, const char *line);
void pelt_ipc_client_poll(struct pelt_ipc_client *c, int64_t now, pelt_ipc_handler handler,
                         void *context);

int pelt_ipc_listen(const char *path);
int pelt_ipc_connect(const char *path);
int pelt_ipc_set_timeout(int fd, int ms);

int pelt_ipc_send_line(int fd, const char *line);
int pelt_ipc_recv_line(int fd, char *buf, size_t len);
int pelt_ipc_recv_line_timeout(int fd, char *buf, size_t len, int timeout_ms);

typedef struct pelt_ipc_server pelt_ipc_server_t;

pelt_ipc_server_t *pelt_ipc_server_new(const char *path);
void pelt_ipc_server_free(pelt_ipc_server_t *srv);
int pelt_ipc_server_fd(pelt_ipc_server_t *srv);
int pelt_ipc_server_accept(pelt_ipc_server_t *srv);
