#pragma once

#include <stdbool.h>

typedef struct pelt_config {
    bool pause_fullscreen;
    bool pause_occupied_workspace;
    bool battery_poster;
    char battery_mode[16];
    char loops_mode[16];
    int gif_fps;
    int gif_crf;
    int transcode_max_width;
    int transcode_max_height;
    int cache_max_mb;
    int fade_ms;
    char blocklist[16][64];
    int blocklist_count;
} pelt_config_t;

void pelt_config_defaults(pelt_config_t *cfg);
int pelt_config_load(pelt_config_t *cfg, const char *path);
int pelt_config_load_default(pelt_config_t *cfg);
bool pelt_loops_should_play(const pelt_config_t *cfg, bool animations_off, bool on_battery);
