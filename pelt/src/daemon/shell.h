#pragma once

#include <stdbool.h>

/* Enable or disable the Anarchy shell background plugin. Returns 0 when the
 * shell accepted the change. */
int peltd_shell_plugin_set(bool enabled);

/* Reports whether a shell plugin command reply indicates acceptance (empty
 * output or "ok" after trimming ASCII whitespace). */
bool peltd_shell_reply_accepted(const char *reply);
