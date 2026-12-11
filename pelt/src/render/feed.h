#pragma once

#include <poll.h>
#include <stdbool.h>

#define PELT_FEED_MAX_CLIENTS 8
#define PELT_FEED_SLOTS 3

struct pelt_feed;
struct pelt_mpv;
struct pelt_egl;

struct pelt_feed *pelt_feed_new(const char *socket_path, struct pelt_egl *egl);
void pelt_feed_free(struct pelt_feed *f);

int pelt_feed_fd(struct pelt_feed *f);
void pelt_feed_accept(struct pelt_feed *f);
int pelt_feed_pollfds(struct pelt_feed *f, struct pollfd *fds);

/* Reads client frame acks and watches for disconnects. Pauses mpv while no
 * client is connected and resumes it when one arrives, so a lock without the
 * feed view costs nothing. */
void pelt_feed_poll_clients(struct pelt_feed *f, struct pelt_mpv *m);

void pelt_feed_start(struct pelt_feed *f);
void pelt_feed_stop(struct pelt_feed *f);
bool pelt_feed_running(struct pelt_feed *f);
bool pelt_feed_has_clients(struct pelt_feed *f);
void pelt_feed_set_target_size(struct pelt_feed *f, int width, int height);

/* Publishes one decoded frame to every connected client. Returns 0 when a
 * frame was rendered and sent. */
int pelt_feed_publish(struct pelt_feed *f, struct pelt_mpv *m);
