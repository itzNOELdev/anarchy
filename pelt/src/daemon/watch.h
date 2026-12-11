#pragma once

struct peltd_watch;

struct peltd_watch *peltd_watch_new(void);
void peltd_watch_free(struct peltd_watch *w);
int peltd_watch_fd(struct peltd_watch *w);
int peltd_watch_poll(struct peltd_watch *w);

int peltd_watch_resolve_current(char *buf, unsigned long len);
int peltd_watch_set_current(const char *path);
