#pragma once

#include <stdbool.h>
#include <stdint.h>
#include <time.h>
#include <sys/types.h>

#include "config.h"
#include "transcode.h"

struct peltd_watch;
struct peltd_hypr;
struct peltd_power;
struct peltd_policy;
struct peltd_ipc;
struct peltd_supervisor;
struct pelt_ipc_client;

#define PELT_INTRO_SHOWN_WAITERS 4

enum peltd_engine {
    PELT_ENGINE_NONE = 0,
    PELT_ENGINE_SHELL = 1,
    PELT_ENGINE_RENDERER = 2,
};

enum peltd_intro_phase {
    PELT_INTRO_IDLE = 0,
    PELT_INTRO_PREPARING = 1,
    PELT_INTRO_PLAYING = 2,
    PELT_INTRO_FINISHING = 3,
};

typedef struct peltd_app {
    pelt_config_t config;
    struct peltd_watch *watch;
    struct peltd_hypr *hypr;
    struct peltd_power *power;
    struct peltd_policy *policy;
    struct peltd_ipc *ipc;
    struct peltd_supervisor *supervisor;
    bool running;
    bool always_animate;

    int engine;
    int shell_enabled; /* -1 unknown, 0 disabled, 1 enabled */
    /* A video is loading behind the shell's still; the shell lets go once
     * the renderer has drawn its first frame. */
    bool handoff_pending;
    /* The renderer holds the outgoing still until it accepts transition-start. */
    bool transition_release_pending;
    int64_t shell_stop_at_ms;
    int64_t shell_retry_at_ms;
    /* A shell call that timed out may still run once the busy shell gets to
     * it, so after a failed release the shell is asked to draw the still again. */
    bool shell_resync;
    int64_t renderer_retry_at_ms;
    /* Until this time a shell peltd has never reached may still be starting. */
    int64_t shell_start_until_ms;
    int64_t renderer_warm_until_ms;
    bool intro_prepared;
    int intro_prepared_fd;
    dev_t intro_prepared_dev;
    ino_t intro_prepared_ino;
    off_t intro_prepared_size;
    struct timespec intro_prepared_mtime;
    struct timespec intro_prepared_ctime;
    /* A login intro prepared at startup: until this time the shell keeps the
     * still it draws by itself, without a handoff the intro would undo. */
    int64_t login_intro_until_ms;
    char login_intro_still[4096];

    char source_path[4096];
    char source_kind[16];
    /* The linked still's theme loop, the still while that loop is the source,
     * a loop that failed, and when a newly linked still may start its loop. */
    char loop_path[4096];
    char loop_still[4096];
    char loop_failed[4096];
    int64_t loop_at_ms;

    char loaded_path[4096];
    char loaded_kind[16];

    /* The media that proved it plays, and the previous media captured when a
     * new load starts. A video that never presents a frame falls back to it. */
    char last_good_path[4096];
    char last_good_kind[16];
    char restore_path[4096];
    char restore_kind[16];
    /* The still on screen when a video load starts, so the renderer can fade
     * the new video in over it. */
    char transition_from[4096];
    bool media_pending;
    bool media_ready;
    int64_t media_deadline_ms;

    peltd_async_job_t *job;
    bool job_is_poster;
    char fail_path[4096];
    char poster_fail_path[4096];
    int render_paused; /* -1 unknown, 0 playing, 1 paused */
    int render_feeding; /* 1 while the lock feed owns the renderer */
    int intro_active; /* 1 while a one-shot intro video owns the renderer */
    int intro_phase;
    int intro_from_still; /* 1 when the intro starts from the shell's still */
    int intro_release_first; /* 1 while a login intro waits for the shell to let go */
    int intro_hold; /* 1 while an intro shows its first frame, paused, until asked to play */
    int64_t intro_hold_until_ms; /* when a held intro plays anyway */
    char intro_path[4096];
    bool intro_shown; /* the intro's first frame reached the screen */
    bool intro_renderer_lost; /* the renderer restarted under the intro, which it no longer has */
    /* Requests answered once the intro's first frame is on screen, or the intro
     * ends without it. Each slot is a client and the generation it had. */
    struct pelt_ipc_client *intro_shown_waiters[PELT_INTRO_SHOWN_WAITERS];
    uint64_t intro_shown_generations[PELT_INTRO_SHOWN_WAITERS];
    dev_t intro_still_dev; /* the still file the intro started from and ends on */
    ino_t intro_still_ino;
    char intro_result[16];
    int64_t intro_deadline_ms;
    /* A shell too busy to release its still is asked again until the deadline. */
    int64_t intro_handoff_retry_at_ms;
    /* The playing clip is paused while the shell holds its still. */
    bool intro_handoff_paused;
    int64_t intro_phase_deadline_ms;
    unsigned long source_generation;
} peltd_app_t;

peltd_app_t *peltd_app_get(void);

void peltd_app_on_background_changed(const char *resolved_path);
void peltd_app_on_policy_changed(void);
void peltd_app_on_job_done(void);
void peltd_app_on_renderer_restarted(void);
void peltd_app_apply_policy(void);
const char *peltd_app_engine(void);
bool peltd_app_renderer_expected(void);
void peltd_app_refresh_monitors_if_idle(void);

int peltd_app_start_intro(const char *path, bool from_still, bool hold);
int peltd_app_play_intro(void);
int peltd_app_warm_renderer(void);
int peltd_app_prepare_intro(const char *path);
void peltd_app_poll_intro(void);
void peltd_app_stop_intro(const char *reason);
bool peltd_app_intro_active(void);
bool peltd_app_intro_still_is(const char *path);
const char *peltd_app_intro_result(void);
void peltd_app_wait_intro_shown(struct pelt_ipc_client *client);
