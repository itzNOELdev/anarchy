# reynard-cli

`reynard-cli` is Reynard's zero-dependency Rust CLI router, installed directly as `/usr/bin/reynard`. It scans `# reynard:*` header metadata across `reynard-*` commands, resolves routes, aliases, group help, prefix help, and JSON/Markdown/check listings, and `exec`s the selected command directly with its command directory restored on `PATH`.

Bin directory resolution order:
1. `REYNARD_ROUTER_BIN_DIR` (when invoked through a checkout's `bin/reynard` shim or symlink)
2. `$REYNARD_PATH/bin` (when `REYNARD_PATH` points at an existing checkout with `bin/`, e.g. `reynard dev link` / `reynard dev try`)
3. `/usr/share/reynard/bin`

`reynard/bin/reynard` is a thin Bash shim that sets `REYNARD_ROUTER_BIN_DIR` to its own directory (without resolving symlinks on the shim itself) and `exec`s `/usr/bin/reynard`.
