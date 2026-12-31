---
name: anarchy-contribute
description: >
  Report an Anarchy bug, suggest a feature, or submit a fix upstream to ferret-linux/anarchy: deciding whether it is Anarchy's bug at all, where it belongs (Anarchy or the program's own project), gathering diagnostics and a capture, searching for duplicates, getting the user's go-ahead, filing or commenting with gh, and opening a pull request from a fork. Triggers: report a bug, file an issue, is this an Anarchy bug, feature request, suggestion, contribute, submit a fix, open a PR to Anarchy.
---

# Contributing to Anarchy

Anarchy lives at https://github.com/ferret-linux/anarchy. Route each request to the right place:

- **Verified bugs** -> GitHub issues on that repo.
- **Feature ideas and suggestions** -> GitHub issues on that repo too, with a title that says it is a suggestion.
- **Support and "is this a bug?" questions** -> answer them here, from the anarchy skill and the manual in `$ANARCHY_PATH/manual/`. File only once it turns out to be a bug.
- **Hardware support** (kernel, firmware, drivers, model quirks) -> the same repo, whose `images/` builds the whole system on Fedora's; a fault in the kernel or a driver itself belongs to Fedora or the driver's project.

## Is It Even Anarchy's Bug?

Be strict here. Anarchy is a configuration layer over Fedora, so a bug inside a third-party application — a file manager, a browser, a GNOME or Qt library — is almost always an upstream bug in **that** project, not in Anarchy.

Anarchy's sphere of control is roughly:

- the `anarchy-*` commands
- the Quickshell shell and its plugins
- the Hyprland and terminal configuration it ships
- its themes
- its image build and update scripts
- how it packages and configures what it installs

A bug in a program Anarchy merely installs is **not** an Anarchy bug unless Anarchy's own packaging or configuration is implicated. If it is not Anarchy's, say so and stop. Suggesting the right upstream project is useful; filing there yourself is not part of this.

## Three Conditions, All Required

1. **It is a verified bug in Anarchy's sphere**, established on evidence.
2. **The user has explicitly agreed.** Show them the exact title and body you propose, and wait for a yes. Never file unprompted.
3. **The machine can file it** — `gh auth status` must succeed. If `gh` is missing or unauthenticated, do not install or authenticate it. Say so, and hand the user the finished text to submit themselves.

## Gather the Details

The bug template asks for system details (CPU, GPU, Anarchy version), a description with steps to reproduce, and diagnostics:

```bash
anarchy version

# Generate the diagnostic log (also written to ~/.local/state/anarchy/debug.log)
anarchy debug --no-sudo --print

# Interactive variant: with gh logged in, `anarchy debug` offers to upload
# the log as a secret gist and prints a shareable URL to include in the
# issue.
```

**Capture the problem on screen.** A screenshot or short recording of the bug is often worth more than the description: `anarchy capture screenshot region`, or `anarchy screenrecord --fullscreen` and `anarchy screenrecord --stop-recording`. Keep recordings short and focused on the misbehavior. When the bug or feature is visual, attach the capture with `gh --attach` wherever you file, comment, or open a PR (below).

For screen-recording failures specifically, rerun with `ANARCHY_SCREENRECORD_DEBUG=true` and paste the contents of `$XDG_RUNTIME_DIR/anarchy-screenrecord.log` (or `${XDG_STATE_HOME:-$HOME/.local/state}/anarchy/anarchy-screenrecord.log` without a session runtime directory).

## Search Before Filing

A duplicate issue costs a maintainer more time than no report at all.

```bash
gh search issues --repo ferret-linux/anarchy "<program> <symptom>"
gh issue list --repo ferret-linux/anarchy --state all --search "<distinctive words>"
```

Search on the program, the symptom, and distinctive details (an error message, a symbol from a backtrace) — not on the wording of the title you were about to write.

`gh search issues` accepts only `open` or `closed` for `--state`, and errors on anything else. Leaving it off searches both, which is what you want here.

Include **closed** issues. A matching issue closed as fixed, when the bug still reproduces on a current system, is a regression — and reporting that is worth far more than another duplicate.

## Adding to an Existing Report

If a plausible match comes back, read it properly first:

```bash
gh issue view <number> --repo ferret-linux/anarchy --comments
```

Confirm it is genuinely the same failure. The same program misbehaving is not the same bug if the trigger or the cause differs.

If it is the same, add to that issue rather than opening a new one — but only when you have something the thread does not already contain: a different reproduction, a symbolized stack where it has none, a narrower trigger, a version where it regressed. A comment that only says the bug happens to you too is noise. If that is all you have, tell the user so and file nothing.

```bash
gh issue comment <number> --repo ferret-linux/anarchy --body "..." [--attach './bug.png#What the bug looks like']
```

## Filing a New Issue

Only when the search turns up nothing that matches:

```bash
gh issue create --repo ferret-linux/anarchy --title "..." --body "..." [--attach './bug.png#What the bug looks like']
```

Include what happened, what was expected, steps to reproduce, system details, and the debug log URL (or the log itself). For a visual problem, attach the screenshot or recording with `--attach` (repeat it for several files; alt text for an image goes after `#`, and a video has none).

## Signing

End the issue or comment with a line naming the model and agent harness that produced it, so a human reader knows it was machine-authored:

> Filed by \<model name\> via \<agent harness\>.

Use your actual model and harness names. If you are not certain of them, say so plainly rather than inventing a version string.

## Submitting a PR

Never develop against `/usr/share/anarchy`. Clone a working copy instead:

```bash
gh repo fork ferret-linux/anarchy --clone
cd anarchy
```

Follow the repository's own `AGENTS.md` for style, testing, and commit conventions — it is the authority on contributions. Keep commits atomic, run `./test/all` before pushing, and open the PR with `gh pr create`. A PR that fixes a visual problem or adds a visual feature includes screenshots or a screencast of it, before and after when something changed, attached with `gh pr create --attach './before.png#Before' --attach './after.png#After'`.
