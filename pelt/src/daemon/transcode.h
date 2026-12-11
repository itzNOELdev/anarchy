#pragma once

#include <stdbool.h>

typedef struct peltd_async_job peltd_async_job_t;

struct peltd_async_result {
    int ok;
    char out[4096];
};

int peltd_transcode_gif(const char *gif_path, int fps, int crf, int max_w, int max_h,
                       char *out_mp4, unsigned long out_len);
int peltd_transcode_poster(const char *video_path, char *out_png, unsigned long out_len);

int peltd_transcode_gif_path(const char *gif_path, int fps, int crf, int max_w, int max_h,
                            char *out_mp4, unsigned long out_len);
int peltd_transcode_poster_path(const char *video_path, char *out_png, unsigned long out_len);
bool peltd_transcode_file_ready(const char *path);

void peltd_transcode_set_cache_limit(int max_mb);
void peltd_transcode_prune_cache(void);
void peltd_transcode_cleanup_cache(void);

peltd_async_job_t *peltd_async_gif(const char *gif_path, int fps, int crf, int max_w, int max_h);
peltd_async_job_t *peltd_async_poster(const char *video_path);
int peltd_async_job_fd(peltd_async_job_t *job);
const char *peltd_async_job_input(peltd_async_job_t *job);
int peltd_async_job_finish(peltd_async_job_t *job, struct peltd_async_result *result);
void peltd_async_job_free(peltd_async_job_t *job);
