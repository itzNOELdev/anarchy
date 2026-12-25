# Passwordless sudo

`anarchy-sudo-passwordless`, which users run as `anarchy security passwordless sudo` (`anarchy-security-passwordless-sudo`), turns passwordless sudo on or off for the numeric UID authenticated by sudo. Its user interface inspects sudo policy without prompting and authenticates only the enable action; fixed installed internal actions run as root and serialize on `/run/lock/anarchy-sudo-passwordless.lock`.

The menu bar's `PasswordlessSudo` indicator runs `--active` when the shell starts and whenever `anarchy.indicators` is refreshed, and shows the passwordless sudo icon in red while access is active. The probe normally reads sudo's noninteractive long policy listing for the installed `__status` action and checks its `!authenticate` tag. If listing requires authentication, it falls back to a noninteractive `__status` call that ignores cached credentials. Neither path prompts. Clicking the active indicator runs `--disable` noninteractively without opening a terminal. The indicator never polls: every enable or disable attempt refreshes it directly.

## The grant

The sudoers rule in `/etc/sudoers.d/99-anarchy-permanent-nopasswd-<uid>` is the only grant record. Publication validates a dot-prefixed temporary file with `visudo`, then atomically renames it into place. The rule lives in `/etc`, so it survives reboots and image updates.

An internal status result is `0` for an active, validated grant and `3` for confirmed inactive access. All other results are errors, including failed authentication and failed revocation. The user interface offers to enable access after result `3` and turns it off after result `0`. It must not turn an inspection failure into a claim that no grant exists. Mismatched accounts, symlinks, and administrator-modified rules are errors, and are left alone.
