# Answers in the Anarchy menu

Agreed 2026-12-30, not started. The Anarchy menu (`Super + Space`) finds apps, commands and settings. It will also work things out, find files and past copies, and search the web. It keeps its look, its size and how it opens. The app launcher (`Super + Alt + Space`) does not change.

## What it adds

| Kind | Typed | `Enter` | `Ctrl + Enter` |
| --- | --- | --- | --- |
| Calculator | `15% of 80`, `sqrt(144) + 3` | Copies the answer | Pastes it into the window in use |
| Units | `35 lb in kg`, `2m to feet` | Copies the answer | Pastes it |
| Time zones | `10am in London`, `now in Tokyo` | Copies the answer | Pastes it |
| Files and folders | `invoice`, `invdec` | Opens it | Shows it in Stash |
| Clipboard | `meeting` | Pastes it | Only copies it |
| Emoji | `smile` | Pastes it | Only copies it |
| Web search | anything | Searches in the default browser | - |

A row says at its end what `Ctrl` does while `Ctrl` is held, as the menu's other rows do.

## Order

1. An answer, when what was typed is a sum or a conversion.
2. Apps, commands and settings, ranked as today.
3. Files and folders, up to three.
4. Clipboard, up to three.
5. Emoji, up to three.
6. Web search, always last.

- Nothing is added before something is typed, nor inside a submenu, nor when a script uses the menu to ask something.
- Files, clipboard and emoji start at three letters.
- Rows that arrive late go below what is there. They never move the chosen row or change what `Enter` does.

## Each kind

**Calculator and units.** `qalc`, from Fedora's `qalculate` and `libqalculate` (about 11 MB installed), added to the image. The text has to look like a sum before it is asked: a number with an operator, a function, or a unit. `7zip` and `2048` are not sums. One `qalc` starts with the first sum, takes the following ones, and ends with the menu. It never fetches currency rates, and an answer it is unsure of is not shown.

**Time zones.** `<time> in <place>`, `now in <place>` and `<time> <place> to <place>`, worked out from the system's own time zone data, daylight saving included. That data names several hundred cities. A short list of ours adds big ones it lacks, such as Mumbai and San Francisco. The row names the place and the day when it is not today. A time zone abbreviation that means several, such as IST, follows the session's own zone when that is one of them.

**Files and folders.** `fd` lists the home folder once when the first three letters are typed, and the list is dropped when the menu closes. Names are matched inside the shell. Hidden files, what a project ignores, the trash and mounted drives are left out. Matching is fuzzy: the letters in their order, with gaps, best at the start of words. A name that contains the text whole comes first, then a shorter and more recently changed one. Only names are searched, never contents.

**Clipboard and emoji.** The clipboard history and the emoji list the desktop already has, with their own search and paste commands. What a password manager marks as secret is never in that history, so it is never here. A password copied from an app that does not mark it is there, as it is in the history today.

**Web search.** One row, `Search <engine> for "<text>"`. Nothing leaves the computer until it is chosen. The text is encoded, so it cannot become part of the address.

## Settings

Under Dock & Launcher in Settings, each with a command:

- Search engine: DuckDuckGo (the default), Google, Bing, Brave, Startpage, Ecosia, Kagi, or an address of your own with `%s` where the text goes.
- Switches for files and folders, clipboard and emoji, and web search. All on.

The calculator has no switch, since it only shows when asked.

## Limits

- The menu opens as fast as before, and typing never waits for a result.
- Nothing runs while the menu is closed, and no process starts for each letter.
- In a home folder of 100,000 files, matching one letter more stays under 10 ms.

## Steps

Each is tried on the desktop and approved before it is committed.

1. Web search, the calculator, units and time zones.
2. Files and folders, clipboard and emoji.
3. Settings and commands, tests for the parsing and the ranking, the manual.

## Left out

- Typo matching, and fuzzy matching of apps, commands and settings: today's search is predictable.
- Previews, learning what is chosen, short names of one's own, asking Jill, open windows, hotkeys, colors, opening typed addresses.
- Results from plugins, which come later.
- Currency, which needs an online service.
