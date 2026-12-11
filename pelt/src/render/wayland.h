#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "display_state.h"

struct pelt_wayland;
struct pelt_egl;
struct pelt_output;

typedef struct pelt_output {
    struct pelt_wayland *owner;
    uint32_t registry_name;
    struct wl_callback *frame_callback;
    struct wl_output *wl_output;
    char name[128];
    int32_t width;
    int32_t height;
    int32_t scale;
    int32_t preferred_scale;
    int32_t buffer_w;
    int32_t buffer_h;
    int configured;
    int frame_pending;
    int frame_ready;
    int skip_render;
    int drm_off;
    /* The last draw was a frame of a running fade, so the next frame
     * callback draws again. */
    int fading;
    /* The opaque region of the surface, and the size that it covers. */
    int opaque;
    int32_t opaque_w;
    int32_t opaque_h;
    int64_t drm_checked_ms;
    pelt_drm_connector_t drm_conn;
    uint64_t swaps;
    uint64_t intro_swaps; /* since the renderer was last given an intro */
    uint64_t swap_failures;
    struct wl_surface *surface;
    struct zwlr_layer_surface_v1 *layer;
    struct wl_egl_window *egl_window;
    struct wp_viewport *viewport;
    struct wp_fractional_scale_v1 *fractional;
    void *egl_surface;
    int egl_w;
    int egl_h;
    int swap_interval_set;
    struct pelt_output *next;
} pelt_output_t;

struct pelt_wayland *pelt_wayland_new(void);
void pelt_wayland_free(struct pelt_wayland *wl);
void pelt_wayland_destroy_outputs(struct pelt_wayland *wl);
void pelt_wayland_set_egl(struct pelt_wayland *wl, struct pelt_egl *egl);
void pelt_wayland_attach_egl(struct pelt_wayland *wl, struct pelt_egl *egl);

struct wl_display *pelt_wayland_display(struct pelt_wayland *wl);
int pelt_wayland_fd(struct pelt_wayland *wl);
int pelt_wayland_dispatch(struct pelt_wayland *wl);
int pelt_wayland_dispatch_pending(struct pelt_wayland *wl);
int pelt_wayland_prepare_read(struct pelt_wayland *wl, bool *want_write);
void pelt_wayland_cancel_read(struct pelt_wayland *wl);
int pelt_wayland_finish_read(struct pelt_wayland *wl, bool readable, bool writable);
void pelt_wayland_flush(struct pelt_wayland *wl);

void pelt_wayland_request_render(void *opaque);
void pelt_wayland_render_pending(struct pelt_wayland *wl);
bool pelt_wayland_has_pending_retry(struct pelt_wayland *wl);
void pelt_wayland_set_skipped(struct pelt_wayland *wl, const char *names);
void pelt_wayland_skipped_list(struct pelt_wayland *wl, char *out, size_t out_len);

pelt_output_t *pelt_wayland_outputs(struct pelt_wayland *wl);
int pelt_wayland_output_count(struct pelt_wayland *wl);
void pelt_wayland_mark_intro(struct pelt_wayland *wl);

void pelt_output_buffer_size(const pelt_output_t *out, int *w, int *h);
void pelt_wayland_outputs_max_size(struct pelt_wayland *wl, int *w, int *h);
