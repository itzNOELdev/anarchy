#pragma once

#include <stdbool.h>
#include <stddef.h>

typedef enum {
    PELT_KIND_UNKNOWN = 0,
    PELT_KIND_STILL = 1,
    PELT_KIND_VIDEO = 2,
    PELT_KIND_GIF = 3,
} pelt_media_kind_t;

pelt_media_kind_t pelt_kind_from_path(const char *path);
const char *pelt_kind_to_string(pelt_media_kind_t kind);

bool pelt_has_suffix_ci(const char *path, const char *suffix);
void pelt_trim(char *s);
