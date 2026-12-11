#pragma once

#include <stdbool.h>

struct peltd_hypr;

struct peltd_hypr *peltd_hypr_new(void);
void peltd_hypr_free(struct peltd_hypr *h);
int peltd_hypr_event_fd(struct peltd_hypr *h);
int peltd_hypr_poll(struct peltd_hypr *h);
void peltd_hypr_tick(struct peltd_hypr *h);

bool peltd_hypr_any_fullscreen(struct peltd_hypr *h);
bool peltd_hypr_any_window_visible(struct peltd_hypr *h);
bool peltd_hypr_all_monitors_off(struct peltd_hypr *h);
bool peltd_hypr_locked(struct peltd_hypr *h);
bool peltd_hypr_animations_off(struct peltd_hypr *h);
int peltd_hypr_monitor_count(struct peltd_hypr *h);
const char *peltd_hypr_covered_names(struct peltd_hypr *h);
void peltd_hypr_refresh(struct peltd_hypr *h);
void peltd_hypr_refresh_clients(struct peltd_hypr *h);
void peltd_hypr_refresh_monitors(struct peltd_hypr *h);
