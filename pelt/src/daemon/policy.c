#include "policy.h"

#include <stdlib.h>
#include <string.h>

#include "daemon.h"
#include "hypr.h"
#include "log.h"
#include "power.h"

struct peltd_policy {
    bool paused;
    bool poster;
    char reason[128];
    bool blocklisted;
    bool manual_pause;
    bool idle_pause;
};

struct peltd_policy *peltd_policy_new(void) {
    struct peltd_policy *p = calloc(1, sizeof(*p));
    if (p) {
        snprintf(p->reason, sizeof(p->reason), "visible");
    }
    return p;
}

void peltd_policy_free(struct peltd_policy *p) {
    free(p);
}

void peltd_policy_recompute(struct peltd_policy *p) {
    peltd_app_t *app;
    bool pause = false;
    bool poster = false;
    const char *reason = "visible";
    if (!p) {
        return;
    }
    app = peltd_app_get();
    if (!app) {
        return;
    }
    if (p->manual_pause) {
        pause = true;
        reason = "manual";
        goto done;
    }
    if (peltd_power_sleeping(app->power)) {
        pause = true;
        reason = "sleep";
        goto done;
    }
    /* No output shows the wallpaper, so always-animate has nothing to show. */
    if (app->hypr && peltd_hypr_all_monitors_off(app->hypr)) {
        pause = true;
        reason = "dpms-off";
        goto done;
    }
    if (app->always_animate) {
        reason = "always-animate";
        goto done;
    }
    if (p->idle_pause) {
        pause = true;
        reason = "idle";
        goto done;
    }
    if ((app->power && peltd_power_locked(app->power)) ||
        (app->hypr && peltd_hypr_locked(app->hypr))) {
        pause = true;
        reason = "locked";
        goto done;
    }
    if (app->power && peltd_power_on_battery(app->power) &&
        !(*app->loop_still && strcmp(app->config.loops_mode, "on") == 0)) {
        bool want_poster = app->config.battery_poster ||
                           strcmp(app->config.battery_mode, "poster") == 0;
        if (want_poster) {
            pause = true;
            poster = true;
            reason = "battery";
            goto done;
        }
        if (strcmp(app->config.battery_mode, "pause") == 0) {
            pause = true;
            reason = "battery";
            goto done;
        }
    }
    if (p->blocklisted) {
        pause = true;
        reason = "blocklist";
        goto done;
    }
    if (app->hypr && app->config.pause_fullscreen && peltd_hypr_any_fullscreen(app->hypr)) {
        pause = true;
        reason = "fullscreen";
        goto done;
    }
    if (app->hypr && app->config.pause_occupied_workspace &&
        peltd_hypr_any_window_visible(app->hypr)) {
        pause = true;
        reason = "occupied";
        goto done;
    }
done:
    if (pause != p->paused || poster != p->poster || strcmp(reason, p->reason) != 0) {
        PELT_INFO("policy pause=%d poster=%d reason=%s", pause, poster, reason);
    }
    p->paused = pause;
    p->poster = poster;
    snprintf(p->reason, sizeof(p->reason), "%s", reason);
}

bool peltd_policy_should_pause(struct peltd_policy *p) {
    return p && p->paused;
}

bool peltd_policy_should_poster(struct peltd_policy *p) {
    return p && p->poster;
}

/* A lock feed bypasses desktop visibility, but preserves explicit pauses and
 * power-saving rules even when "locked" is the highest-priority reason. */
bool peltd_policy_allows_feed(struct peltd_policy *p) {
    peltd_app_t *app = peltd_app_get();
    if (!p || !app || p->manual_pause || peltd_power_sleeping(app->power) ||
        (app->hypr && peltd_hypr_all_monitors_off(app->hypr))) return false;
    if (app->always_animate) return true;
    bool battery_pause = peltd_power_on_battery(app->power) &&
                         !(*app->loop_still && strcmp(app->config.loops_mode, "on") == 0) &&
                         (app->config.battery_poster ||
                          strcmp(app->config.battery_mode, "poster") == 0 ||
                          strcmp(app->config.battery_mode, "pause") == 0);
    return !p->idle_pause && !p->blocklisted && !battery_pause;
}

const char *peltd_policy_reason(struct peltd_policy *p) {
    return p ? p->reason : "";
}

void peltd_policy_set_blocklisted(struct peltd_policy *p, bool blocked) {
    if (p && p->blocklisted != blocked) {
        p->blocklisted = blocked;
        peltd_policy_recompute(p);
    }
}

void peltd_policy_set_manual_pause(struct peltd_policy *p, bool paused) {
    if (p) {
        p->manual_pause = paused;
    }
}

bool peltd_policy_manual_pause(struct peltd_policy *p) {
    return p && p->manual_pause;
}

void peltd_policy_set_idle_pause(struct peltd_policy *p, bool paused) {
    if (p) {
        p->idle_pause = paused;
    }
}

bool peltd_policy_idle_pause(struct peltd_policy *p) {
    return p && p->idle_pause;
}
