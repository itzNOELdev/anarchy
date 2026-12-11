#include "shell.h"

#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "log.h"
#include "pelt_spawn.h"

/* Prefer the first anarchy-shell on PATH, then the session Anarchy tree. */
static const char *shell_command(void) {
    static char resolved[PATH_MAX];
    const char *path = getenv("PATH");
    if (path) {
        const char *cursor = path;
        while (*cursor) {
            const char *end = strchr(cursor, ':');
            size_t len = end ? (size_t)(end - cursor) : strlen(cursor);
            char candidate[PATH_MAX];
            if (len > 0 && len < sizeof(candidate)) {
                snprintf(candidate, sizeof(candidate), "%.*s/anarchy-shell", (int)len, cursor);
                if (access(candidate, X_OK) == 0) {
                    snprintf(resolved, sizeof(resolved), "%s", candidate);
                    return resolved;
                }
            }
            cursor = end ? end + 1 : cursor + len;
        }
    }
    {
        const char *anarchy = getenv("ANARCHY_PATH");
        if (anarchy && *anarchy) {
            snprintf(resolved, sizeof(resolved), "%s/bin/anarchy-shell", anarchy);
            if (access(resolved, X_OK) == 0) {
                return resolved;
            }
        }
    }
    return "anarchy-shell";
}

int peltd_shell_plugin_set(bool enabled) {
    char log[4096];
    const char *command = shell_command();
    char *argv[] = { (char *)command, "shell", "setPluginEnabled", "anarchy.background",
                     (char *)(enabled ? "true" : "false"), NULL };
    char *suspend[] = { (char *)command, "background", "setSuspended",
                        (char *)(enabled ? "false" : "true"), NULL };
    /* anarchy-shell gives the shell 2 seconds to answer by default. A shell
     * that is still starting, as at login, can take longer to switch a
     * plugin, so let it use most of the time this call waits for it. */
    setenv("ANARCHY_SHELL_IPC_TIMEOUT", "4s", 0);
    /* Prevent any fallback to qs ipc from blocking on qtengine/xdg-desktop-portal. */
    setenv("QT_QPA_PLATFORMTHEME", "", 1);
    setenv("QT_NO_XDG_DESKTOP_PORTAL", "1", 1);
    if (pelt_spawn_capture(command, suspend, log, sizeof(log), 5000) != 0 &&
        pelt_spawn_capture(command, argv, log, sizeof(log), 5000) != 0) {
        PELT_WARN("shell background %s failed: %s", enabled ? "enable" : "disable",
                 log[0] ? log : "command failed");
        return -1;
    }
    PELT_INFO("shell background %s", enabled ? "enabled" : "disabled");
    return 0;
}
