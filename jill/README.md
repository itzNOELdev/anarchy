# Jill

Jill is Anarchy's assistant, a paper ferret who lives on a card at the top left of the screen. This folder is her helper; her card and drawing are in `anarchy/shell/plugins/jill/`. She is experimental and off until `anarchy toggle jill` turns her on.

| Part | What it does |
| --- | --- |
| `src/main.rs` | The programs: `jill daemon`, which holds the conversation, `jill mcp`, which an agent starts to reach her tools, and `jill ask` for a terminal |
| `src/hub.rs` | What the card shows, who is connected, and the questions only the user can answer |
| `src/tools.rs` | Everything she can do |
| `src/rules.rs` | What each command or file needs: nothing, one yes for the task, a yes every time, the system's password, or never |
| `src/undo.rs` | What taking a task back needs |
| `src/store.rs` | What she remembers, and the history |
| `src/claude.rs` | Claude Code as her thinking |
| `src/jill.md` | Her instructions |

## What keeps her safe

- The agent has only her tools and its own reading ones, so everything it does passes the hub. What the card shows is what the helper runs, never the agent's account of it.
- An answer counts only from the desktop's own shell, checked by the program at the other end of the socket and by its control group. Nothing she starts can say yes for the user.
- The rules read a command as text. Anything they cannot read asks, so a mistake there costs a question rather than a file.
- Memory is added to and never changed. Only the user can delete from it.

## Building

```bash
cargo build --release
cargo test
```

It needs SQLite's development files. In a debug build, `JILL_TEST_ANSWERS=1` lets any client answer, for tests, and `JILL_MODEL` picks Claude's model.
