# Command Metadata

Read this before adding or changing commands in `bin/`.

Commands in `bin/` can declare CLI metadata in comments near the top of the
file. `bin/reynard` scans the first 80 lines, and tests expect command metadata
to remain valid.

Supported metadata keys:

- `# reynard:group=...` - override the command group inferred from the filename
- `# reynard:name=...` - override the command name inferred from the filename
- `# reynard:summary=...` - short help text
- `# reynard:args=...` - usage arguments
- `# reynard:subcommand=<args> — <summary>` - one line per subcommand, for a command that takes subcommands (`reynard bar use <id>`, `reynard bar reset`, ...); listings and help show each on its own row with its own summary, and `args` is derived from them
- `# reynard:complete=<command> [args]` - a `reynard-*` command whose output, one per line, completes the first argument (`reynard-theme-set` uses `reynard-theme-list --folders`)
- `# reynard:examples=...` - examples separated with ` | `
- `# reynard:alias=...` / `# reynard:aliases=...` - alternate routes
- `# reynard:hidden=true` - hide from default command listings
- `# reynard:requires-sudo=true` - mark commands that require sudo

Only use `reynard:examples` where there are args that need explaining.

Prefer explicit metadata for user-facing commands. Keep routes consistent with
the filename unless there is a deliberate alias or compatibility route.

Example:

```bash
# reynard:summary=Take a screenshot
# reynard:args=[smart|region|windows|fullscreen] [slurp|copy]
# reynard:examples=reynard screenshot | reynard capture screenshot region
```
