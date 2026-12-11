#pragma once

#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>

typedef enum {
    PELT_LOG_DEBUG = 0,
    PELT_LOG_INFO = 1,
    PELT_LOG_WARN = 2,
    PELT_LOG_ERROR = 3,
} pelt_log_level_t;

void pelt_log_init(const char *tag, pelt_log_level_t level);
void pelt_log_set_level(pelt_log_level_t level);

void pelt_log(pelt_log_level_t level, const char *file, int line, const char *fmt, ...)
    __attribute__((format(printf, 4, 5)));

#define PELT_DEBUG(...) pelt_log(PELT_LOG_DEBUG, __FILE__, __LINE__, __VA_ARGS__)
#define PELT_INFO(...) pelt_log(PELT_LOG_INFO, __FILE__, __LINE__, __VA_ARGS__)
#define PELT_WARN(...) pelt_log(PELT_LOG_WARN, __FILE__, __LINE__, __VA_ARGS__)
#define PELT_ERROR(...) pelt_log(PELT_LOG_ERROR, __FILE__, __LINE__, __VA_ARGS__)
