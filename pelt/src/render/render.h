#pragma once

#include <stdbool.h>

struct pelt_wayland;
struct pelt_egl;
struct pelt_mpv;
struct pelt_still;
struct pelt_render_ipc;
struct pelt_feed;

typedef struct pelt_app {
    struct pelt_wayland *wl;
    struct pelt_egl *egl;
    struct pelt_mpv *mpv;
    struct pelt_still *still;
    struct pelt_still *transition;
    struct pelt_render_ipc *ipc;
    struct pelt_feed *feed;
    bool running;
    bool paused;
    bool feeding;
    bool intro;
    bool intro_waiting;
    bool preparing;
    int fade_ms;
    char current_path[4096];
    char current_kind[16];
} pelt_app_t;

pelt_app_t *pelt_app_get(void);

void pelt_app_request_render(void);
void pelt_app_on_outputs_changed(void);
