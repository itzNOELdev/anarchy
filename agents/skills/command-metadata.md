# Command Metadata

Read this before adding or changing commands in `bin/`.

Commands in `bin/` can declare CLI metadata in comments near the top of the
file. `bin/anarchy` scans the first 80 lines, and tests expect command metadata
to remain valid.

Supported metadata keys:

- `# anarchy:group=...` - override the command group inferred from the filename
- `# anarchy:name=...` - override the command name inferred from the filename
- `# anarchy:summary=...` - short help text
- `# anarchy:args=...` - usage arguments
- `# anarchy:subcommand=<args> — <summary>` - one line per subcommand, for a command that takes subcommands (`anarchy bar use <id>`, `anarchy bar reset`, ...); listings and help show each on its own row with its own summary, and `args` is derived from them
- `# anarchy:complete=<command> [args]` - an `anarchy-*` command whose output, one per line, completes the first argument (`anarchy-theme-set` uses `anarchy-theme-list --folders`)
- `# anarchy:examples=...` - examples separated with ` | `
- `# anarchy:alias=...` / `# anarchy:aliases=...` - alternate routes
- `# anarchy:hidden=true` - hide from default command listings
- `# anarchy:requires-sudo=true` - mark commands that require sudo

Only use `anarchy:examples` where there are args that need explaining.

Prefer explicit metadata for user-facing commands. Keep routes consistent with
the filename unless there is a deliberate alias or compatibility route.

Example:

```bash
# anarchy:summary=Take a screenshot
# anarchy:args=[smart|region|windows|fullscreen] [slurp|copy]
# anarchy:examples=anarchy screenshot | anarchy capture screenshot region
```
