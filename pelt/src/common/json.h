#pragma once
#include <stdbool.h>
#include "yyjson.h"

/* The caller frees the returned JSON string. */
char *pelt_json_quote(const char *value);
bool pelt_json_ok(const char *reply);
bool pelt_json_path(yyjson_val *value);
