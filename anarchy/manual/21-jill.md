# Jill, the Assistant

Jill is a small paper ferret who lives in the corner of your screen. Ask her for something in plain words, typed or spoken, and she does it: finds what fills your disk, tidies a folder, changes your theme, installs an app, or explains what an error on the screen means.

She is experimental, and off until you turn her on in Settings, under _Jill_, or with `anarchy toggle jill`. She isn't in Tiny mode.

### Who she thinks with

Jill is the face, the voice and the rules. The thinking is done by an [AI agent](32-ai.md) you already have: Claude Code, Codex, OpenCode, Antigravity, Pi, or a model on your own computer with Ollama. The name on her card shows which one, and picking it there changes the agent, its model and how hard it thinks.

She is as good as what she thinks with. The small models that fit on a laptop manage simple things and get lost in longer ones.

### Asking her

| Do this | To |
| --- | --- |
| Tap the Copilot key | Open or close her card, and type |
| Hold the Copilot key | Ask one thing aloud, until you let go |
| Tap the Copilot key twice, quickly | Talk back and forth, hands-free; one tap ends it |
| `Super + Ctrl + J` | Open her card on a keyboard without a Copilot key |
| `anarchy jill ask "…"` | Ask from a terminal |
| `Esc` | Stop her, or close the card |

In a hands-free conversation she knows you are done when you pause, and the conversation ends when you say "thanks, Jill" or stay quiet for eight seconds. While she works or talks you can say "stop", "wait" and "go on", "skip that" or "quieter", or simply say what you want instead.

Your voice is turned into text on your own computer, by the same model as your [dictation](15-text-extraction-dictation.md), and the recording is deleted right after.

**Hey Jill.** Turn on _Answer to "Hey Jill"_ in Settings and you can start with her name, and go straight on: "Hey Jill, what's the time?" "Hey Jill, stop" also stops something she is doing quietly. This keeps the microphone on while she is on. It listens only for her name, on your computer, and not while the screen is locked. A television saying something close to it may wake her now and then.

### Her voice

Jill answers in writing until you download a voice, in Settings under _Jill_. It is 400 MB, and its license is shown first. There are five: Hazel, Ivy, Juniper, Willow and Olive. After that she answers aloud when you spoke to her, or always, or never, as you choose.

### What she asks first

Jill decides nothing about what is safe. Her helper, a program of its own, checks each step before it runs, whatever the agent says.

| What | When she asks |
| --- | --- |
| Looking, opening apps, the theme, the volume | Never |
| Changing files, apps and settings, using the mouse | Once for each request |
| Deleting for good, sending | Every time |
| Anything that needs an administrator | Every time, and then the system asks for your password or fingerprint |

![Jill's card, asking before she moves two files to the Trash](images/jill-asking.webp)

The card always shows the exact command or change, and it says so itself when something was refused or failed. You can answer with the buttons, or say yes or no. Settings, under _Jill_, can make her ask before every change, or only before what _Undo_ can't put back, and can stop a spoken yes from counting.

Files she moves, edits or puts in the Trash can be put back with _Undo_ on the card. Messages that were sent, payments and files deleted for good cannot.

### Letting her see and use the screen

Both are off until you turn them on in Settings, under _Jill_.

- **See my screen** lets her look at the window in front when a request needs it. The picture goes to the company behind the agent, and is deleted here right after. She never looks while a password manager is open.
- **Use my mouse and keyboard** lets her click and type in your apps. She asks first, a border shows around the screen while she has them, and `Esc`, any key you press while she types, or moving the mouse takes them back. She never types into a terminal, a password window or the lock screen.

It is slower than doing it yourself, since she looks, acts and looks again. It is most useful for the steps you find hard, and least in games and drawing.

### Doing things later

"Every morning at nine, tell me if a disk is nearly full." "At six, remind me what is still in Downloads." Jill shows you when it will run and what she will do, and you say yes once.

A scheduled job only looks and tells you. When it wants to change something, it stops there, and a notification lets you take it up with her. Jobs don't run while she is turned off. When you turn her back on, she asks whether to run or delete any one-time job you missed. Settings lists them, to pause or delete.

### What she remembers

Tell her to remember something, and she does: "Remember that my printer is the one in the hall." She asks before she saves an idea of her own, and never saves passwords, keys or card numbers. Your memories and past conversations stay on your computer, and Settings, under _Jill_, is where you search, delete and export what she remembers, clear past conversations, and choose how long they are kept.

Your requests, and what she reads to answer them, go to the company behind the agent, unless she thinks with Ollama. Deleting her memories doesn't delete their copies.
