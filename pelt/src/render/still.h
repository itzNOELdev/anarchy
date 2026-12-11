#pragma once

#include <stdbool.h>

struct pelt_still;
struct pelt_wayland;
struct pelt_egl;
struct pelt_output;

struct pelt_still *pelt_still_new(struct pelt_wayland *wl, struct pelt_egl *egl);
void pelt_still_free(struct pelt_still *s);

int pelt_still_start(struct pelt_still *s, const char *path, int max_w, int max_h);
int pelt_still_poll(struct pelt_still *s);
int pelt_still_fd(struct pelt_still *s);
void pelt_still_cancel(struct pelt_still *s);
bool pelt_still_busy(struct pelt_still *s);
bool pelt_still_transition_waiting(struct pelt_still *s);
int pelt_still_decoded_max(struct pelt_still *s, int *w, int *h);

void pelt_still_unload(struct pelt_still *s);
bool pelt_still_has_image(struct pelt_still *s);
const char *pelt_still_path(struct pelt_still *s);

bool pelt_still_render_output(struct pelt_still *s, struct pelt_output *out);
void pelt_still_render_opaque(struct pelt_still *s, struct pelt_output *out);
bool pelt_still_render_overlay(struct pelt_still *s, struct pelt_output *out);
void pelt_still_set_fade_ms(struct pelt_still *s, int ms);
void pelt_still_set_fade_out(struct pelt_still *s, int ms);
void pelt_still_set_fade_in(struct pelt_still *s, int ms);
void pelt_still_set_held(struct pelt_still *s, bool held);
bool pelt_still_fade_done(struct pelt_still *s);
bool pelt_still_fades_out(struct pelt_still *s);
bool pelt_still_held(struct pelt_still *s);
bool pelt_still_needs_frames(struct pelt_still *s);
bool pelt_still_opaque(struct pelt_still *s);
