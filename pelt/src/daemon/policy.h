#pragma once

#include <stdbool.h>

struct peltd_policy;

struct peltd_policy *peltd_policy_new(void);
void peltd_policy_free(struct peltd_policy *p);

void peltd_policy_recompute(struct peltd_policy *p);
bool peltd_policy_should_pause(struct peltd_policy *p);
bool peltd_policy_should_poster(struct peltd_policy *p);
bool peltd_policy_allows_feed(struct peltd_policy *p);
const char *peltd_policy_reason(struct peltd_policy *p);

void peltd_policy_set_blocklisted(struct peltd_policy *p, bool blocked);
void peltd_policy_set_manual_pause(struct peltd_policy *p, bool paused);
bool peltd_policy_manual_pause(struct peltd_policy *p);
void peltd_policy_set_idle_pause(struct peltd_policy *p, bool paused);
bool peltd_policy_idle_pause(struct peltd_policy *p);
