# Jill

Jill is Reynard's assistant, a paper ferret who lives on a card at the top left of the screen. This folder is her helper; her card and drawing are in `reynard/shell/plugins/jill/`. She is experimental and off until `reynard toggle jill` turns her on.

| Part | What it does |
| --- | --- |
| `src/main.rs` | The programs: `jill daemon`, which holds the conversation, `jill mcp`, which an agent starts to reach her tools, and `jill ask` for a terminal |
| `src/hub.rs` | What the card shows, who is connected, and the questions only the user can answer |
| `src/tools.rs` | Everything she can do |
| `src/rules.rs` | What each command or file needs: nothing, one yes for the task, a yes every time, the system's password, or never |
| `src/undo.rs` | What taking a task back needs |
| `src/store.rs` | What she remembers, and the history |
| `src/minds.rs` | The agents she can think with, their models, and which one the user chose |
| `src/wire.rs` | An agent's program at the other end of a pipe |
| `src/claude.rs`, `codex.rs`, `acp.rs`, `pi.rs`, `ollama.rs` | Claude Code, Codex, OpenCode and Antigravity, Pi, and Ollama as her thinking |
| `src/own.rs` | An agent's own file tool, in the one request the user opened it for |
| `src/jill.md` | Her instructions |

## What keeps her safe

- The agent has only her tools and its own reading ones, so everything it does passes the hub. Each is shut in with its own settings, and whatever it asks that the helper does not know is refused, so an agent that changes stops working rather than acting unasked. What the card shows is what the helper runs, never the agent's account of it.
- An answer counts only from the desktop's own shell, checked by the program at the other end of the socket and by its control group. Nothing she starts can say yes for the user.
- The rules read a command as text. Anything they cannot read asks, so a mistake there costs a question rather than a file.
- Memory is added to and never changed. Only the user can delete from it.

## Building

```bash
cargo build --release
cargo test
```

It needs SQLite's development files. In a debug build, `JILL_TEST_ANSWERS=1` lets any client answer, for tests.

`tests/agents` runs her with the real agents in a throwaway home and checks that each still works and still obeys. It uses your own accounts, so it is not part of `cargo test`: run it after changing a connection, and when an agent has had an update. `tests/agents claude=haiku codex` runs only those, with a model of your choice.

## License

GPL-3.0, in [LICENSE](LICENSE).
