# Jill, Anarchy's assistant

Design for a papercraft ferret you talk or type to, who does things on your PC. She ships as one complete version, off by default and marked experimental, and is not offered in Tiny mode.

Items marked **(unproven)** depend on the tests in step 1 of the build order. If one fails, the design is changed with the user before anything is built on it.

## Goals

1. Useful across the whole PC: settings, files, apps, answers, the screen, and other apps' windows.
2. Usable without touching anything: start, ask, approve and stop by voice.
3. Works with the agent the user already has, through that agent's own login.
4. Asks before major actions, and the asking is enforced by Jill's helper rather than requested of the model.
5. Nothing runs while she is idle, except the wake-word listener when the user turns it on.

## Non-goals

- Watching the screen or recording sound in the background.
- Acting on her own, beyond scheduled jobs the user approved.
- Replacing the user's coding agents or changing how they behave.

## Look

One card at the top left of the screen, in the theme's colors, border and corners. It has two sizes, each fixed for the monitor and its scale. The normal card is a circle with Jill in it and a rectangle of the same height with the words and buttons, joined by a short bridge and drawn as one outline. Her circle has the same size and place in both, so only the sheet moves when they switch. The expanded card is one tall sheet with her circle growing out of its top left corner, and shows the whole conversation; it is still a card, never an app or an editor. The arrows in the top right corner or Ctrl+E switch between them, and Esc goes back to the normal one. The message box is one soft step lighter than the card, as far from its edge on the left, right and bottom, and its one solid button sends, or stops her while she works. New conversation is on its left; the expanded card gives the words a line of their own above the buttons and names the agent and model she thinks with. Her questions are answered in the same box. When the card opens her circle comes first, and she pushes the rectangle out of it. It takes the keyboard when the user opens it, and gives it up as soon as they turn to another window. She has her own look and never uses the dictation popup, so recordings are started with `voxtype record start --no-osd`. She has six poses: resting, hello, listening, working, needs your answer, speaking. The ring around her follows the microphone while the user talks and her own voice while she speaks. When the card is closed only a bar icon shows: Jill asleep, curled in a ring.

## Reaching her

| Action | Result |
| --- | --- |
| Tap the Copilot key | Opens and closes her card |
| Hold the Copilot key | One quick question; pressing another key cancels it |
| Tap the Copilot key twice | A hands-free conversation, which one tap ends |
| Say "Hey Jill" (opt-in) | The same, without touching anything |
| Super + Ctrl + J, or the bar icon | Opens and closes her card, on keyboards without a Copilot key too |
| `anarchy jill ask "…"` | Ask from a terminal |
| Say "stop", or press Esc | Stops what she is doing. While she speaks, any speech pauses her at once, and she goes on if it was nothing |
| Say "thanks, Jill", or stay silent | Ends the conversation |

## What happens to a request

1. Voxtype turns speech into text on this PC. In a hands-free conversation the user has finished after about 1.8 seconds of silence (a pause inside a sentence measured 1.4); holding the Copilot key needs no wait.
2. The helper adds her instructions, the memories that fit, and a few facts: time, theme, Anarchy version, and the app in front. Selected text is added only when the request refers to it.
3. The agent thinks, using Jill's tools.
4. The helper checks each action against the asking rules.
5. The action runs, with a way to undo it saved first where one exists, and she reports the result. When something fails she says so, and says what had already changed.

Speech while she talks or works in a hands-free conversation pauses her voice at once and holds her next action until it is understood. A command that is already running may not be possible to halt halfway; the card says so. The helper matches the common words itself, without the agent:

| Heard | What she does |
| --- | --- |
| "Stop", "cancel", "enough", "shut up" | Stops talking and stops the job |
| "Pause", "wait", "hold on", "one second" | Holds everything until "continue" or "go on" |
| "Quieter", "skip that" | Does that and keeps the job |
| Any other sentence | Goes to the agent as a new instruction |
| No words, such as a cough | Carries on |
| Something short and unclear | Stays quiet and asks "Stop, or carry on?" |

Outside a conversation the microphone is off, so a silent job is stopped with Esc, the card's button, or "Hey Jill, stop" where the wake word is on.

## Asking

| Action | Rule |
| --- | --- |
| Looking, opening apps, theme, volume | Runs without asking |
| Changing files, installing or removing apps, using the mouse | Asks once per task, by button or voice |
| Deleting for good, sending, paying | She is told to ask every time, and the user says what they agree to |
| Admin | The system's password or fingerprint window, never voice |

- A spoken yes counts only right after a question, and only for that question. The helper matches it, never the model. An unclear answer is asked again; silence is a no.
- Allow rules the user has set in their agent do not skip Jill's questions.
- A scheduled job does only what was approved when it was created. Anything else waits for the user.
- An agent is started without its own ways to change things: its shell and file editing are off, and it changes things only through Jill's tools, so every action passes the helper. An agent that cannot be limited this way may only look and answer.
- When Jill's tools cannot do something, the agent may ask, through Jill, to use one of its own tools. The card names the agent, the tool and the reason, and says that Jill may not be able to undo it. A yes, by button or voice, opens that one tool for that one request; then it is locked again. Deleting for good, sending, paying and admin actions keep their own rules. An agent that cannot open a single tool, or cannot ask before each action with it, does not get this.
- The card shows the command or action the helper really ran, never the agent's own account of it. In the tests a small local model (`qwen3.5:4b`) was refused a command and still answered "Done!", so after a refusal or a failure the card says so itself, whatever the agent replies.

## Parts

| Part | Made with |
| --- | --- |
| Card and Jill | QML, in the shell |
| Helper: agents, approvals, tools, memory, undo, schedules | Rust, in `jill/` |
| Tools for agents | An MCP server inside the helper |
| Hearing | Voxtype |
| Voice | Supertonic 3, an optional download whose license is shown first |
| Wake word | A small local listener, to be chosen (unproven) |
| Seeing the screen | `grim`, Tesseract, and the accessibility tree where an app has one |
| Mouse and keyboard | Warren's `hypr-input` |

The helper starts on first use and quits after a few idle minutes. Schedules are systemd user timers.

| Agent | Connection | Its own changes are off through |
| --- | --- | --- |
| Claude Code | Streaming JSON | `--tools` with only the reading and file tools, and `--setting-sources ''`. The file tools ask, and the helper refuses them |
| Codex | `codex app-server` | The read-only sandbox, its shell, apps and other extras off, the user's own MCP servers off, and only Jill's tool calls accepted by the helper |
| OpenCode | ACP | `permissions` rules in Jill's folder: deny all, allow `jill_*` and the web, and ask for `edit` and `shell`, which the helper refuses |
| Antigravity | ACP | The helper refuses every permission request that is not for Jill's tools or for reading. It writes in `/tmp` without asking, so it runs under `bwrap` with every disk read-only but for its own folders. It is not started while the user has "always allow" rules saved in it |
| Pi | RPC mode | `--tools` with only `mcp__jill__*`, since it reads without asking, and none of the user's extensions |
| Ollama | Its own API, from the helper | There is no agent in between, only Jill's tools. Through Pi it was slow and often empty |

Each connection sets a long tool timeout, since a user may take minutes to answer.

An agent's own tool is opened for one request like this, as tested with a file-writing tool. In each case the tool was shut before, its shell stayed shut meanwhile, and it was shut again after:

| Agent | How one tool is opened |
| --- | --- |
| Claude Code | The helper accepts its permission requests for `Write`, `Edit` and `NotebookEdit` |
| Codex | The helper accepts that kind of request (`item/fileChange/requestApproval`); its instructions must say that `apply_patch` is put to the user, or it does not try |
| OpenCode | The helper accepts permission requests of that tool's `kind` |
| Antigravity, Pi, Ollama | Not offered: the first two use a tool without asking, at least in some places, and Ollama has none |

She starts with the default agent when it is one of these, and otherwise asks the user to pick one. The model's name in the larger card opens the list of installed agents and the models each one says it has. Beside each model are the effort levels the agent reports for it; on Auto, Codex and Antigravity think at low and the others at their own default. The choice is kept in `~/.config/anarchy/jill.json`, and the new agent is given the conversation so far.

The clock button in the larger card lists the past conversations, which can be searched, read again and carried on.

## What she knows

Who she is, her rules, how to speak, and the basics the user has told her are always given. The skills Anarchy ships are used as they are, and new ones cover tidying files, fixing PC problems, and using the screen and mouse. Her instructions live in her own folder, never in the shared `AGENTS.md`, so coding agents never act as Jill.

## The screen, the mouse and the keyboard

Both are separate switches, off at first. An agent is not given the tools of a switch that is off. Looking is one screenshot at a time, only when a request needs it, and the card says so while it happens. While she has the mouse a border shows, and moving the mouse or pressing Esc takes control back at once. Her card lets go of the keyboard meanwhile, and the shell tells the helper which parts of its panels can be clicked, so she never clicks her own card or a notification.

Screenshots are in the screen's real pixels and the pointer moves in scaled ones, so positions are converted by the monitor's scale.

She can never press her own Allow button, use a password window or the lock screen, or type into a terminal, which would get around the asking rules.

## Storage

```
~/.local/share/anarchy/jill/
├── memory.db       what she remembers
├── history.db      tasks, approvals and what she did
├── schedules.db    scheduled jobs
├── undo/           copies for undoing, one folder per task
├── backups/        the last 7 daily copies of memory.db
└── agent/          her instructions and skills
```

`memory.db` holds memories, their sources (agent, task, reason, date), replacements, the allowed types, and a log.

- Agents reach it only through the helper's remember and recall tools.
- It is add-only: triggers refuse a change to a saved fact. A new fact replaces an old one by a recorded link, and only current facts are used.
- Only the user can delete. A deletion removes the fact, the ones it replaced, and their copies in the backups; the log keeps that it happened, not the text.
- What the user asks her to remember is saved. Her own suggestions are confirmed first. Text from pages or the screen is never saved by itself.
- Anything recognized as a password, key or card number is refused.
- The file is checked at start, and a backup is made only after the check passes.

Voice recordings and screenshots are deleted after use. Undo copies have a size limit, oldest first.

## Settings › Jill

| Option | Starts as |
| --- | --- |
| Jill | Off |
| Agent | The default agent, if supported |
| Keep listening between turns | On |
| Approve by voice | On |
| When to ask | Major actions, with stricter and looser choices |
| Answer aloud (when talked to, always, never) and the voice: Hazel, Ivy, Juniper, Willow or Olive | When talked to, once the voice is downloaded; Willow |
| "Hey Jill" (at most 50 MB of memory while listening, nothing when off; LiveKit WakeWord trained once by us with its standard recipe, which measures 43 MB, 0.17% of a core in a quiet room and 1% in constant noise) | Off |
| See my screen | Off |
| Use my mouse and keyboard | Off |
| Memory, and asking before saving her ideas | On, on |
| Keep task history | 90 days |

The memory page also searches, filters, deletes by item, date or agent, shows the storage used, clears each part, and exports to Markdown. Schedules can be paused and deleted. The menu has only the on and off switch.

## Known limits

- She is as good as the agent, and small local models are weaker.
- She looks, acts and looks again, so clicking is slower than watching live video, and weak in games, drawing and video editing.
- The helper cannot always tell that a button sends or pays.
- A nearby person or video could say yes to a major action.
- A page can try to trick her. Asking lowers that risk but does not remove it.
- Undo covers file changes, the Trash and settings, not sent messages, payments or permanent deletions.
- An agent that runs commands does so as the user, so file permissions cannot keep it out of her folder. The helper refuses commands that name it.
- Screen reading is English only at first.
- A one-off job whose time passes while Jill is off does not run by itself. Turning her on asks once about each in a notification, with "Run now" and "Delete". One missed while only the PC was off runs at the next login, and a repeating one waits for its next time.
- The trained "Hey Jill" heard one person's five tries out of five at a score of 0.5, and four at 0.7. In 8 hours of recorded speech and music it woke 6 times at 0.5 and never at 0.7; those recordings may overlap with its training, so real use can be worse. It is unreliable while someone else talks nearly as loudly (none of five). She answers from 0.5, since a quick or quiet "Hey Jill" scored 0.68 on a real laptop, and only once the dictation model reads her name in the same sound, since "Hey Joe" scores as high as "Hey Jill". The model may write the name joined to the word before it, as in "Hejill", and faint sound is made louder before it is read. Ten made-up voices scored 0.81 to 0.96 in 29 of 30 tries and 0.63 in one; the score is still to be settled with several people's voices.
- With echo cancelling, her own voice from the speakers was removed completely and the user's "stop" came through, but the light speech model wrote it as "star". So the pause reacts to speech, not to the word, and while she is only talking, "no" and the words "stop" is mistaken for stop her too. A cough or another person can pause her too. Tested with one voice.
- Her voice plays straight to the speakers, and the canceller only listens to them. Played through the canceller on a real sound card, more than a third of its 10 ms pieces were lost, which was heard as cracks; played straight, none were. The threads that make her voice sleep while they wait, because spinning ones kept the sound itself waiting.

Speech recognition, screen reading, her voice, memory and history stay on this PC. The request as text, and whatever a task reads, go to the agent's company, except with Ollama. Clearing her data does not clear their copies or the agent's own logs, and the settings page says so.

## Build order

1. Test the unproven parts, in a scratch folder and a hidden desktop.
2. Typed Jill: card, helper, Claude Code, asking, memory, undo.
3. The other agents.
4. Hands-free talking, approving by voice, her voice, the wake word.
5. The screen.
6. The mouse and keyboard.
7. Longer jobs and schedules.
8. Settings, manual, and checks of safety, speed and memory.

The user tries each step before the next begins. Asking, memory and mouse control get a second full check. Nothing is released until all eight are done.
