#pragma once

#include <stdbool.h>

struct pelt_mpv;
struct pelt_wayland;
struct pelt_output;

struct pelt_mpv *pelt_mpv_new(struct pelt_wayland *wl);
void pelt_mpv_free(struct pelt_mpv *m);

int pelt_mpv_load(struct pelt_mpv *m, const char *path, bool loop);
void pelt_mpv_stop(struct pelt_mpv *m);
void pelt_mpv_set_paused(struct pelt_mpv *m, bool paused);
void pelt_mpv_set_muted(struct pelt_mpv *m, bool muted);
bool pelt_mpv_eof(struct pelt_mpv *m);

bool pelt_mpv_has_video(struct pelt_mpv *m);
bool pelt_mpv_is_paused(struct pelt_mpv *m);
bool pelt_mpv_ready(struct pelt_mpv *m);
bool pelt_mpv_has_frame(struct pelt_mpv *m);
const char *pelt_mpv_path(struct pelt_mpv *m);
int pelt_mpv_video_size(struct pelt_mpv *m, int *w, int *h);

int pelt_mpv_fd(struct pelt_mpv *m);
bool pelt_mpv_process_updates(struct pelt_mpv *m);
void pelt_mpv_render_output(struct pelt_mpv *m, struct pelt_output *out);
int pelt_mpv_render_fbo(struct pelt_mpv *m, int fbo, int w, int h);
int pelt_mpv_prepare_frame(struct pelt_mpv *m, int w, int h);
int pelt_mpv_snapshot(struct pelt_mpv *m, const char *path, int w, int h);
void pelt_mpv_report_swap(struct pelt_mpv *m);
double pelt_mpv_time_pos(struct pelt_mpv *m);
/* How many copies of the file the current loop plays as; 1 for a file on its own. */
int pelt_mpv_loop_copies(struct pelt_mpv *m);
const char *pelt_mpv_error(struct pelt_mpv *m);
const char *pelt_mpv_hwdec(struct pelt_mpv *m);
