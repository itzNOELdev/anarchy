#pragma once

#include <stdint.h>

struct pelt_egl;
struct pelt_wayland;
struct pelt_output;

struct pelt_egl *pelt_egl_new(struct pelt_wayland *wl);
void pelt_egl_free(struct pelt_egl *egl);
int pelt_egl_make_current(struct pelt_egl *egl);

void *pelt_egl_display(struct pelt_egl *egl);
void *pelt_egl_context(struct pelt_egl *egl);
void *pelt_egl_config(struct pelt_egl *egl);

void *pelt_egl_create_window_surface(struct pelt_egl *egl, void *egl_window);
void pelt_egl_destroy_output(struct pelt_egl *egl, struct pelt_output *out);

int pelt_egl_prepare_output(struct pelt_egl *egl, struct pelt_output *out);
int pelt_egl_swap_output(struct pelt_egl *egl, struct pelt_output *out);
void pelt_egl_clear_output(struct pelt_egl *egl, struct pelt_output *out, float r, float g, float b,
                          float a);

unsigned int pelt_egl_tex_from_rgba(struct pelt_egl *egl, const uint8_t *rgba, int w, int h);
void pelt_egl_tex_free(struct pelt_egl *egl, unsigned int tex);
void pelt_egl_draw_texture(struct pelt_egl *egl, struct pelt_output *out, unsigned int tex,
                          float alpha, int tex_w, int tex_h);
void pelt_egl_draw_texture_overlay(struct pelt_egl *egl, struct pelt_output *out, unsigned int tex,
                                  float alpha, int tex_w, int tex_h);
