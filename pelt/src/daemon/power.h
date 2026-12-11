#pragma once

#include <stdbool.h>
#include <stdint.h>

struct peltd_power;

struct peltd_power *peltd_power_new(void);
void peltd_power_free(struct peltd_power *p);
int peltd_power_fd_system(struct peltd_power *p);
int64_t peltd_power_retry_at_ms(struct peltd_power *p);
int peltd_power_poll(struct peltd_power *p);

bool peltd_power_on_battery(struct peltd_power *p);
bool peltd_power_locked(struct peltd_power *p);
bool peltd_power_sleeping(struct peltd_power *p);
