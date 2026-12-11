#pragma once

#include <stdbool.h>

/* Enable or disable the Anarchy shell background plugin. Returns 0 when the
 * shell accepted the change. */
int peltd_shell_plugin_set(bool enabled);
