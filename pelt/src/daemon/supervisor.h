#pragma once

#include <stdbool.h>

struct peltd_supervisor;

struct peltd_supervisor *peltd_supervisor_new(const char *daemon_socket);
void peltd_supervisor_free(struct peltd_supervisor *s);

/* Spawns the renderer without waiting for its socket so daemon init can overlap. */
int peltd_supervisor_prewarm(struct peltd_supervisor *s);
/* Returns 0 when the renderer has its socket, 1 while a slow renderer still
 * starts, and -1 on failure. */
int peltd_supervisor_ensure_running(struct peltd_supervisor *s);
/* Returns 1 once a renderer that was still starting has its socket. */
int peltd_supervisor_poll_start(struct peltd_supervisor *s);
bool peltd_supervisor_starting(struct peltd_supervisor *s);
void peltd_supervisor_reap(struct peltd_supervisor *s);
void peltd_supervisor_stop(struct peltd_supervisor *s);

int peltd_supervisor_send(struct peltd_supervisor *s, const char *line, char *reply,
                         unsigned long reply_len);
int peltd_supervisor_load(struct peltd_supervisor *s, const char *path, const char *kind,
                         const char *from, bool hold);
int peltd_supervisor_pause(struct peltd_supervisor *s);
int peltd_supervisor_resume(struct peltd_supervisor *s);
int peltd_supervisor_feed_start(struct peltd_supervisor *s);
int peltd_supervisor_feed_stop(struct peltd_supervisor *s);
int peltd_supervisor_stop_render(struct peltd_supervisor *s);
int peltd_supervisor_intro_show(struct peltd_supervisor *s);
int peltd_supervisor_fade(struct peltd_supervisor *s, int ms);
int peltd_render_is_alive(struct peltd_supervisor *s);
