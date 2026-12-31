# Trail

![Trail showing the hotkeys chapter, with every chapter listed beside it](docs/trail.png)

Trail is where you read the Reynard manual. It's one window with the chapters on the left and the page on the right, and it follows your Reynard theme, font and text size as they change. Everything is on your computer, so it works offline and always matches the version you have installed.

Open it from _Learn > Reynard_ in the Reynard menu, or from a terminal:

```bash
reynard manual                     # the first page
reynard manual hotkeys             # a chapter
reynard manual terminal#tmux       # a heading in one
reynard manual screen recording    # anything else is searched for
```

## Keys

| Key | Does |
| --- | --- |
| `/`, Ctrl+F | Search the manual; ↑ ↓ pick a result, Enter opens it, Esc leaves |
| ↑ ↓, J K | Scroll |
| Space, Shift+Space | Next screen, the one before |
| ← →, P N | Previous and next chapter |
| Backspace, Alt+← / Alt+→ | Back to where you were, forward again; so do the mouse's side buttons |
| Home, End | Top and bottom of the page |
| Ctrl + / Ctrl - | Bigger and smaller text, Ctrl 0 to reset |
| B | Show or hide the chapters |
| ? | Show the keys |
| Q | Quit |

## The manual

Trail shows the Markdown in `$REYNARD_PATH/manual`. Its `README.md` is the table of contents: a chapter shows up once it has a line there. `bin/test` fails when a chapter is missing from it, or when a link or picture in the manual leads nowhere.

Pictures follow the theme too. They're taken in the colors listed in the manual's `images/palette.toml`, and Trail turns those into the current theme's as it loads them. A picture named under `own_colors` there keeps its own. SVG symbols go through the same step, and can stand between words or in a table.

## Building

`bin/build` builds it and `bin/test` runs the tests, with the packages in `packaging/build-requires`. It is written in C++ and Qt Quick, like Den and Stash.

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
