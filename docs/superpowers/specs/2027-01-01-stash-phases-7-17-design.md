# Stash · Files for Anarchy

**Implementation specification and Gemini handoff · Phases 7–17 · 1 January 2027**

| Field | Value |
| --- | --- |
| Repository | Anarchy, with the desktop under `reynard/` and the file manager under `stash/` |
| Starting revision | `547917961` on `main`, after the Phase 6 LocalSend work |
| State | Design ready for implementation. All checkboxes below describe future work. |
| First deliverable | Phase 7, starting with 7.1. Finish and verify the requested scope before moving to another phase. |
| Primary experience | A fast, keyboard-friendly file manager that keeps the current folder, selection and destination obvious at every window size. |
| Reference products | Strata for navigation and preview behavior, Flea for search, organization and desktop workflows. Stash keeps its own Qt implementation and Anarchy identity. |

## 1. Start here

### Prompt to give Gemini

> Read the repository's AGENTS.md, then read this entire specification. Inspect the current checkout and preserve the user's work. Begin implementing Phase 7 in Stash, starting with 7.1. Make working changes, run focused tests, verify the UI in an isolated compositor and make atomic commits on main. Proceed through 7.6 unless I give you a narrower scope. Stop before Phase 8. Report what passed, what could not be verified, any departures from this spec, and the commits. Do not publish, pin, install over my desktop or start a release.

The prompt above is a suggested assignment. A request to read, review or revise this file alone does not authorize implementation. The user's latest explicit scope controls where work starts and stops. When assigned a later phase, read its dependencies and reuse what exists. Never assume the baseline commit is still HEAD or reset the checkout to match it.

### How to read this document

- **Required** means part of the named phase's acceptance criteria. A checkbox covers its numbered requirement and the behavior immediately below it.
- **Default** specifies what a new user sees. Preserve compatible existing preferences on upgrade. New defaults, shortcut proposals and numeric limits below are design decisions for this handoff. They can be revised by the owner.
- **Optional** means expose a choice or separately installable capability as specified. A feature described as off by default must do no background work until enabled.
- **Later** and **research** identify work outside the current deliverable. Do not implement a later system just to satisfy a dependency that can use an existing interface.
- Use requirement IDs in tests, progress notes or review descriptions where useful. Mark a box complete only with evidence. If a change is partial, leave its box open and identify the missing behavior.
- Paths are relative to the repository root unless a section says otherwise. References to source filenames alone mean `stash/src/`.

### Roadmap

| Phase | Deliverable | Required foundations |
| --- | --- | --- |
| [7](#phase-7) | Tabs, predictable columns, split panes | Existing windows, views, file operations |
| [8](#phase-8) | Shared Shelf, clipboard and content drops | Stable selection and destination routing |
| [9](#phase-9) | Preferences, commands, keyboard profiles | Scope and focus rules from 7 |
| [10](#phase-10) | Ranked search, tags, smart folders | Search model, privacy controls |
| [11](#phase-11) | Sidebar, saved places and appearance | Preferences, tags and collections |
| [12](#phase-12) | Quick Look, archives and richer previews | Preview isolation and cancellation |
| [13](#phase-13) | Operations center and advanced file actions | Existing FileOps, stable job ownership |
| [14](#phase-14) | Properties, storage, devices | Jobs and capability checks |
| [15](#phase-15) | Git and an optional terminal | Tab ownership and action registry |
| [16](#phase-16) | Plugin manager and service integrations | Commands, permissions, jobs and previews |
| [17](#phase-17) | Desktop integration and final polish | Stable application interfaces |
| [Every phase](#verification) | Performance, accessibility, privacy, tests and documentation | Part of every deliverable |

## 2. Baseline to preserve

Read [Stash's README](../../../stash/README.md), [plugin guide](../../../stash/docs/plugins.md), [localization guide](../../../stash/docs/i18n.md), [CMake setup](../../../stash/CMakeLists.txt) and [package recipe](../../../stash/packaging/build.sh). Inspect code and tests before choosing implementation details. This is a working file manager used by other applications as their file chooser.

| Area | Existing behavior and starting points |
| --- | --- |
| Window lifetime | `main.cpp`, `windows.{h,cpp}`, `Main.qml`. Windows share process resources. Each pane has a Backend, FileOps and QML context. The primary pane currently doubles as the window. The second pane is created through `Windows::openSplit`. |
| Browsing | `backend.*`, `foldermodel.*`, `FolderPane.qml`, `FolderColumns.qml`, `FolderList.qml`, `FolderGrid.qml`. Responsive columns, collapsed vertical ancestors, remembered divider proportions, list tree, grid and split views already exist. |
| Selection and input | `Selecting.qml`, `Band.qml`, `inputmode.*`, `FileRow.qml`, `FileTile.qml`, `PathBar.qml`. Preserve range, additive, rectangle, select-all and invert selection. Preserve click-to-edit across the path field. |
| Search | Type to narrow here. `/` or `Ctrl+F` searches below. Search and path editing have separate fields. Existing ordered fuzzy matching and `ext:` filtering must keep working. The recursive worker currently passes a 1,000-match limit. |
| File work | `fileops.*`, `FileMenu.qml`, `BatchRenameDialog.qml`, `ClashDialog.qml`, `FolderDrop.qml`, `ItemDrop.qml`, `FileDrag.qml`. Preserve undo/redo, queue and cancellation, Trash, templates, batch rename preview, per-folder ordering, Open With and terminal working directory. |
| Places and services | `places.*`, `disks.*`, `Sidebar.qml`, `mounter.*`, `NetworkDialog.qml`, `nearby.*`, `NearbyDialog.qml`. Preserve pins, reordering, drive actions, saved servers, GVfs prompts, user-approved LocalSend and the optional external app action. |
| Appearance | `theme.*`, `Glyph.qml`, `PaperIcon.qml`, `Melt.qml` and shared Stash controls. The desktop icon pack is authoritative unless the user selects an override. Papercraft, Symbolic and discovered installed packs remain available. |
| Previews | `PreviewPane.qml`, `PreviewWindow.qml`, `previewer.*`, `thumbnails.*`, `PdfPreview.qml` and `MediaPreview.qml`. Preserve the preview process boundary, thumbnail sharing and optional runtime modules. |
| Integration | `chooser.*`, `ChooserBar.qml`, `foreignparent.*`, `filemanager1.*`, `plugins.*` and `notifications.*`. Preserve Open/Save, directory selection, multiple files, filters, parent association, external reveal and plugin compatibility. |

**Known verification gaps at handoff.** Earlier runs reported three failing data cases in `ThemeChooserTests::chooserKeepsBothColumnsVisibleAtLargeTextScale` and one failure in `UiTests::keyboardNavigationHidesMouseHoverAndMouseHidesKeyboardHighlights`. Earlier baseline comparisons reproduced them. Reassess against the actual starting checkout if affected. Phase 7 must address the navigation and layout behavior it touches, including these cases. Preserve useful assertions about readability, focus and safe activation. Change an old fixed-width expectation only when the adaptive rule supersedes it and the replacement still catches the original problem. Phase 6 verified transfers between isolated Stash endpoints. A real SMB mount and an independent LocalSend client still need verification. These checks do not block unrelated tab work.

## 3. Rules for all phases

### Repository and delivery

1. Follow [AGENTS.md](../../../AGENTS.md) and any nearer project instructions. Read the matching task guides before touching their areas. In particular use [visual verification](../../../reynard/agents/skills/visual-verification.md) for UI work, [motion](../../../reynard/agents/skills/motion.md) for shell transitions, [shell development](../../../reynard/agents/skills/shell-dev.md) for Quickshell changes and [acceptance tests](../../../reynard/agents/skills/acceptance-tests.md) for VM acceptance work.
2. Check `git status -sb` and the relevant history. Preserve unrelated edits. Work on `main` in coherent, buildable commits. No amending, rebasing, destructive resets, force pushes, shipping pins or pushes. Publish only under a separate explicit release request.
3. Keep application changes in `stash/`. Desktop changes belong in `reynard/` when explicitly in scope. Avoid edits to other forks, upstream mirrors or unrelated configurations. Respect the repository's two-space indentation, Bash rules and full-line Markdown convention.
4. Stay with Qt 6, C++, QML and the existing build and package system. Reuse shared controls and established services. Explain each new dependency, its runtime availability and its fallback. Add required packages to the correct build or RPM recipe. Use the project software catalog for optional desktop software. Do not modify the user's installed system to satisfy tests.
5. Treat competitor documentation as behavioral research. Implement original code and visual assets. Verify compatibility and preserve licensing notices before reusing any third-party material.
6. Update help, README, translations, plugin contracts and relevant manuals alongside behavior. New QML strings use `qsTr`, C++ uses `tr`, and counted forms belong in `stash/src/i18n/en.json`. Prefer structured helper events with translation in the UI. Keep developer guidance separate from the user manual.

### Ownership and state

| Scope | Owns | Lifetime and isolation |
| --- | --- | --- |
| Application | Theme, thumbnail cache, places, configured commands, optional search index, shared Shelf and job registry as introduced | Shared by normal windows. No implicit network discovery or indexing at startup. |
| Window | Pane arrangement, active pane, recently closed tabs, overlay routing, window-local dialogs | Destroying a window releases subscriptions. Other windows retain their state and jobs. |
| Pane | Ordered tabs, active tab ID, focus return target, available geometry | Two independent groups at most. A pane always has an active page while visible. |
| Tab | Location, history, view, zoom, hidden-file and search state, per-directory selection and scroll snapshots, preview choice | Stable ID independent of index, title, filename and QML delegate lifetime. |
| Directory or collection | Listing generation, sort, cursor identity, selected item identities, range anchor, scroll anchor and pixel offset | Store identity plus a fallback row, never a row number alone. Virtual results carry their original paths. |
| Operation | Immutable sources, destination, conflict policy, progress, cancellation, result and undo information | Lifetime independent of visual delegates. A job can continue after its initiating tab closes. |

- A visible pane can have a live view per active tab. Inactive tabs may keep lightweight state and rebuild views lazily. Never allow hidden views to own shortcuts, accept drops, play media or continue speculative work. Bound inactive model caches. Retain logical state when evicting a view.
- Apply results only if the owner, location and request generation still match. A delayed folder load, preview, mount, search or plugin reply must never navigate another tab or replace a newer selection. Cancel obsolete work when possible.
- Use Qt ownership, guarded asynchronous callbacks and explicit teardown. No raw pointers to destroyed panes. Keep long filesystem operations and network round trips off the UI thread. Use file watches, service signals and bounded event-driven refreshes. No idle polling.
- Preserve existing settings keys, templates, bookmarks and theme overrides. Version new persistent records. Use Qt standard configuration, state and cache locations consistent with the existing app. Persist small preferences with QSettings and replace structured state atomically. Avoid lost updates between windows. Invalid records fall back individually. Keep the original recoverable when migration fails.
- A saved location is a reference. File changes, moves, disconnections and remounts can invalidate it. Never apply a destructive operation to a replacement file merely because it occupies an old path. Revalidate before committing work.

### Input, layout and motion

- Input precedence is active modal or popup, focused editor or embedded terminal, focused preview, active pane and tab, then window actions. One physical action must have one effect. Editors retain text selection, input methods, clipboard and undo. Escape dismisses the topmost transient state first. A second Escape can act on the underlying view.
- Preserve keyboard focus across delegate recycling, watcher refreshes and asynchronous completions. Keyboard movement suppresses stale hover until deliberate pointer movement or a new pointer action. Hidden or fading controls must release input immediately. A right-click on a selected item keeps its selection. A right-click outside it targets the clicked item. Context menus retain the target captured on opening.
- Command destinations follow explicit intent. Keyboard paste uses the focused directory, then the active real folder. A context-menu paste uses the clicked folder or column background. A drop uses its visibly highlighted target. Hover alone never redirects a keyboard mutation. Virtual roots without a concrete destination must ask for one or disable the action with a reason.
- Use logical Qt dimensions and existing text and zoom scales. Never multiply layout dimensions by device pixel ratio twice. Preserve full-height separators, active column readability, narrow-window ancestor strips and remembered sizes. Collapse optional chrome before truncating critical actions. Every icon-only control needs an accessible name, tooltip, visible focus and a usable hit area.
- Keep a quiet default window. Reveal tabs, Shelf, progress, contextual actions and metadata only when useful. Use theme tokens, desktop icons and text contrast. Give state a label or shape as well as color. Support mirrored layouts, long translated strings, keyboard-only input and large text.
- Follow the desktop's live open and close durations, scale and reduced-motion setting via Theme and shared motion components. Favor short fades and subtle scale changes. Avoid staged entrances, bounces or animated geometry that moves a drop target during a drag. Zero duration must settle immediately, release exiting objects and stop infinite animations. Keep intentional interaction delays distinct from animation durations.

### File safety and privacy

- Preserve filenames and URI boundaries, including spaces, percent escapes, non-ASCII names, leading dots and leading dashes. Pass command arguments separately. Never interpolate filenames into shell programs. Keep display strings separate from actionable paths.
- Use existing collision handling and undo infrastructure. Never silently overwrite, follow a link during recursive mutation, move a directory into itself, delete originals before a destination is committed or report partial success as complete. Predictable errors must offer recovery. Destructive confirmation names the operation, target and scope.
- Keep personal data local. No telemetry, remote metadata lookup, automatic cloud login, unattended device pairing or background crawling by default. Treat filenames, archive members, clipboard formats, network responses, documents and plugin output as untrusted data. Never log passwords, access tokens, PINs or complete sensitive requests.
- Use user-session services and narrowly scoped system authorization for privileged operations. Never run the entire GUI as root. Never initiate real formatting, flashing, deletion, external sends or privileged changes during tests. Use isolated disposable fixtures.
- Preserve the portal chooser's smaller layout, filters, save-name behavior, modal key routing, parent association and exactly-one reply. No ordinary session restore, tab management, terminal, Shelf history, plugin installation or unsolicited service prompts in the chooser. Keep launcher paths, explicit file reveals and chooser requests higher priority than any remembered session.

<a id="phase-7"></a>
## 4. Phase 7 · Tabs, columns and split panes

**User outcome.** Leave a project open, find assets in another folder, compare the two side by side, and return to the same file and scroll position without losing work.

### 7.1 · Separate a browser page from its window

- [ ] **7.1.1** Trace `Windows::open`, `makePane`, `openSplit`, `closeSplit`, `Backend`, `FolderPane`, `Main.qml` and the chooser call chain. Document which objects own file jobs, history, dialogs, shortcuts and working directory updates. Establish focused regression coverage for the single-page case before multiplying pages.
- [ ] **7.1.2** Introduce a stable page identity and a pane-local ordered tab model. Keep one page initially. Preserve the current window API for callers that open a location, show a file, launch a chooser or query the current backend. Route title, path bar, sidebar, selection count, view and sort controls to the active page.
- [ ] **7.1.3** Separate the view lifetime from work that must finish. Retain a busy execution context until completion or hand the work to an existing longer-lived owner. A job needing a conflict decision must remain reachable. Do not wait for Phase 13 to make close safe.
- [ ] **7.1.4** Give asynchronous requests a page identity and generation. Inactive pages may record completions but must never steal focus, reopen a preview or change another page's working directory. Stop media on hide. Preserve a page's own terminal destination.
- [ ] **7.1.5** Deliver the single-page refactor as a working change before adding tab chrome. Do not create a second application shell, GUI process, thumbnail cache or plugin manager for each tab.

**Acceptance.** Existing single-window, split, chooser, new-window and reveal workflows still work. Opening and closing a page repeatedly leaves no orphan focus scopes, duplicate shortcuts or growth in watchers. A delayed result for page A cannot change page B after switching or closing A.

### 7.2 · Tab strip and lifecycle

- [ ] **7.2.1** Each normal pane owns its tabs. Hide the strip with a single unpinned tab by default. Expose New Tab through the folder menu and keyboard even while hidden. Place the strip adjacent to the pane path bar. Do not reduce the sidebar's usable width.
- [ ] **7.2.2** A new tab opens the active real location. A duplicate copies the location and view settings into independent state. Middle-clicking a folder or bookmark opens it in the background. Offer foreground and background actions in the menu. Ordinary clicks keep their present behavior.
- [ ] **7.2.3** Show folder name, an appropriate icon, a clear active state and pin state. For identical basenames show the shortest distinguishing parent or host. Tooltips and accessible names expose the full safe location. Elide the middle of long labels. Keep the active tab reachable with scrolling and an overflow list.
- [ ] **7.2.4** Support reordering, pinning, unpinning, duplicate, close, close others and reopen. Keep pinned tabs grouped at the leading edge. Exclude pinned tabs from bulk close. Direct close of a pinned tab offers unpin or cancel. Pinning alone does not opt the user into restoring a private session.
- [ ] **7.2.5** Closing the active tab selects its right neighbor if available, otherwise its left neighbor. Closing a background tab keeps the active identity. Keep up to 20 closed local locations and positions per window in memory. Reopen the most recent first. Missing locations offer a parent or removal from history. Clear the history on window close.
- [ ] **7.2.6** Drag tabs between panes or regular windows. Detach through a menu or a completed drag outside a supported window. Confirm the receiver owns a working page before removing the source. Escape, failed transfer and compositor cancellation keep the source unchanged. On Wayland, use supported drag and window APIs. Preserve the menu alternative if a compositor cannot distinguish cancellation from detachment.
- [ ] **7.2.7** A folder dropped in unused strip space opens a tab. A file dropped there reveals it in its parent without moving it. Dragging files over a tab can temporarily reveal its folder. A filesystem action occurs only on a valid destination drop. A cancelled peek restores the previous page and selection.
- [ ] **7.2.8** Close and reopen, duplicate and detach never resubmit pending network requests or duplicate jobs. Closing during a destructive confirmation cannot silently accept it. If an active transfer would lose its last owner, offer Keep Open or Cancel Transfer and wait for a safe cancellation boundary.

#### Proposed keyboard contract

| Input | Normal window behavior | Important exception |
| --- | --- | --- |
| `Ctrl+T` | New tab in the active pane | Suppress in a chooser or modal |
| `Ctrl+Shift+T` | Reopen last closed tab | No action with empty history |
| `Ctrl+Tab` / `Ctrl+Shift+Tab` | Next or previous tab within this pane, wrapping | Plain Tab still moves between sidebar, panes and details |
| `Ctrl+PageDown` / `Ctrl+PageUp` | Next or previous tab in strip order | Focused widgets with a stronger claim keep the input |
| `Ctrl+Shift+PageDown` / `Ctrl+Shift+PageUp` | Reorder within the pinned or unpinned group | Stop at a boundary |
| `Ctrl+W` | Close the active tab when the active pane has more than one | With one tab in each pane preserve closing the secondary pane. With one primary tab and several secondary tabs, focus the secondary pane and require an explicit close choice. Never silently close several tabs. Preserve existing behavior in an unsplit one-tab window. |
| `Ctrl+N` / `Ctrl+Alt+N` | New window / open a second pane | Preserve existing binding and chooser guards |
| `Ctrl+1` / `Ctrl+2` / `Ctrl+3` | Columns / list / grid | Do not repurpose these for numbered tabs |
| `Ctrl+L` / `Alt+D` | Edit location | Typing in the listing continues to filter instead |
| `Ctrl+F` / `/` | Recursive search | Preserve chooser filter shortcut precedence |
| `Ctrl+K` / `Ctrl+Shift+K` | Network / LocalSend | Keep Phase 6 assignments |
| `Ctrl+S` / `Ctrl+Shift+S` / `Ctrl+Alt+S` | Existing sort actions | A Shelf shortcut must not displace them |
| `F5` / `F2` / `Ctrl+P` | Reload / rename / pin folder | Commander-style actions require an explicit profile |

Check application, editor, terminal and desktop conflicts before binding new keys. Keep conflicting new actions in menus until a safe assignment exists. Update the shortcut overlay in the same change.

### 7.3 · Directory memory and column behavior

- [ ] **7.3.1** Restore the selected identities, range anchor, cursor, first visible item and pixel offset per directory per tab. Back and forward restore the prior context. Going up reveals the child just left. View changes preserve selection. If the anchored item disappeared, choose the closest surviving neighbor and clamp the offset.
- [ ] **7.3.2** Distinguish the keyboard cursor, multi-selection and path through the columns. Show only one keyboard cursor. Preserve quiet ancestor selections. Focusing an earlier column leaves descendants visible until navigation changes the path. A blank click clears the targeted selection without opening a folder.
- [ ] **7.3.3** Compute available space after sidebar, dividers, strips and optional preview. Reserve a readable active folder first. Show as many useful ancestors as fit, then compress older ones into labeled vertical strips with accessible names and a way to reach deeper history. Never leave an empty preview reservation when nothing can use it.
- [ ] **7.3.4** Keep divider drag immediate and bounded. Preserve user proportions across equivalent layouts. Keep the existing double-click reset. Add **Fit to Names** in the divider menu using a bounded sample of loaded rows and current font metrics. Fit must leave room for the active column. Expose the same reset and fit actions without a pointer.
- [ ] **7.3.5** Reveal a truncated name on deliberate hover and expose it to assistive technology. Optional hover peeking is off by default. Peeking never commits history, changes file selection or moves the paste destination. Keyboard input, Escape and leaving the target cancel it.
- [ ] **7.3.6** Allow a user to lock one visible ancestor as a reference in a tab. Keep it visible when room permits. In a narrow viewport retain a marked strip. Unlock explicitly or on leaving its branch. Always prioritize the active folder.

**Acceptance.** Navigate ten levels deep, scroll, select multiple files, resize through several column counts, switch tabs and return. The active item stays reachable and retained ancestors do not steal commands. At 720×460 and 150% text scale, the current folder stays usable even if only one column fits. At 875×600 the chooser shows two readable columns when they fit. Repeat with RTL, touchpad, keyboard and no animations.

### 7.4 · Independent split panes

- [ ] **7.4.1** Support side-by-side and stacked layouts. Add a draggable, keyboard-adjustable separator, independent remembered ratios per orientation, a reset to equal sizes and Swap Panes. Swapping moves complete tab groups. Keep focus on the same logical page.
- [ ] **7.4.2** Give each group its own active tab, navigation, zoom, scroll, filter and selection. Keep one shared sidebar acting on the last intentionally activated pane. Indicate the destination with a subtle accent and a readable path.
- [ ] **7.4.3** Provide Open in Other Pane, Show This Location in Other Pane, Copy to Other Pane and Move to Other Pane. If unsplit, opening creates a second group. Copy and move need a valid second destination before enabling. Use FileOps and the existing conflict and undo rules. The clipboard remains intact.
- [ ] **7.4.4** When both panes cannot stay readable, show one group with an obvious switch to the other. Preserve both groups and restore the split when room returns. No silent tab loss, no minimum-width overflow.
- [ ] **7.4.5** Offer linked navigation as an explicit toggle with two anchor roots. Mirror relative subpaths only. Stop and explain when the other side lacks a folder, the root is left or a mount vanishes. Never create missing folders or propagate file operations automatically.
- [ ] **7.4.6** Offer a first read-only Compare Folders view for immediate children. Show only left, only right, changed and apparently equal based on name, kind, size and timestamp. Label uncertain matches. Full recursive comparison and content checks belong to Phase 13.

### 7.5 · Optional session restoration

- [ ] **7.5.1** Start with session restore off. Offer Home, a chosen folder or the last normal workspace. Use a small versioned snapshot of safe local locations, tab order, pins, active IDs, layout, orientation, ratios and view settings. Remember no passwords, raw searches, clipboard payloads, preview contents or pending operations.
- [ ] **7.5.2** Explicit launch arguments and file-manager service requests take precedence. Do not restore ordinary tabs into a portal dialog. Coordinate with [desktop session restore](2026-12-30-session-restore-design.md) so a restored window is created once. Do not block first paint on unavailable volumes.
- [ ] **7.5.3** Load the active location first. Restore other tabs lazily. Missing or offline locations show an explanation, Retry, Choose Another Folder and Close. Do not reconnect remote shares without explicit intent. On corrupt state, open a usable local window and offer reset. Provide Clear Session Data.

### 7.6 · Phase 7 exit tests

| ID | Exercise | Required result |
| --- | --- | --- |
| T7-01 | Tab A has a search, Tab B a multi-selection, Tab C a grid. Cycle rapidly while folders load. | Each page restores its own content and focus. No duplicate commands or stale preview. |
| T7-02 | Start copying from A. Switch to B, close A and trigger a conflict. | One operation, accessible decision, no implicit overwrite, no navigation in B. |
| T7-03 | Reorder, pin, bulk-close, reopen twice, detach and cancel a drag. | Stable identities, correct order, protected pins and no lost pages. |
| T7-04 | Leave the pointer on a different column, navigate with keys, paste and open a terminal. | Paste uses keyboard focus. Terminal uses the requested working directory. |
| T7-05 | Open an unreadable folder, remove a selected file externally and refresh during range selection. | Clear feedback, valid focus and no operation applied to the wrong item. |
| T7-06 | Resize and swap populated splits, then shrink to a single visible group and expand. | Independent state and ratios survive. No inaccessible controls. |
| T7-07 | Open a chooser, use filters, type a save name and cancel. Then use an external reveal request. | Exactly one chooser answer. No restored tab leak. External file is selected in its parent. |
| T7-08 | Enable and disable restore, remove a bookmarked mount and supply malformed state. | Local startup remains usable. No network authentication, duplicate windows or operation replay. |
| T7-09 | Put the pointer over an unpin button, move to keyboard focus, then click after the button hides. | The visible row opens. The bookmark remains pinned. |
| T7-10 | Switch, close and reopen on large directories with animation enabled and disabled. | No blank or wrong folder flash, steady resource use and immediate input. |

**Stop after Phase 7 under the suggested assignment.** Report the result against T7-01 through T7-10. Leave the Shelf, preferences overhaul and other later phases for their own assignments.

<a id="phase-8"></a>
## 5. Phase 8 · Stash Shelf and clipboard

**User outcome.** Gather files from different places, continue browsing and perform one deliberate action on the collection. The Shelf holds references. Adding, removing and clearing references leave the originals untouched.

- [ ] **8.1 · Surface.** Provide Add to Shelf in applicable menus and a compact count pill when populated, open or receiving a drag. Use a nonmodal drawer below the browser so Miller columns retain their width. In short windows use a collapsible overlay with an explicit close control. Never cover a live drop destination. Escape dismisses the drawer and restores prior focus.
- [ ] **8.2 · Model.** Share one ordered collection across normal Stash windows in a running session. Store stable reference, safe display path, identity where available, item kind, pin state and availability. Adding the same entry twice is idempotent. A parent directory subsumes descendants for recursive actions. Preserve pinned references and report overlapping selections. Treat a symlink as its own entry. Do not expand a directory to count its contents just to display it.
- [ ] **8.3 · Actions.** Drag in from tabs, folders, other windows or compatible apps. Drag out all or selected references as standard file URLs. Support keyboard selection, reorder, reveal original, pin, remove, clear unpinned, Copy Here, Move Here, Share, LocalSend and Compress. Print the concrete destination above mutating actions. Use the same command and job logic as direct operations.
- [ ] **8.4 · Failure and privacy.** Ordinary references expire after the last normal window closes. Persist explicitly pinned safe local references only. Do not automatically mount, fetch or restore private content. Missing, replaced, trashed and disconnected entries stay distinguishable. Offer locate, retry, skip or remove. Require revalidation before mutation. Remove successful moved entries, retain failures, and keep copied entries until cleared. No ordinary file clipboard changes on Shelf add or remove.
- [ ] **8.5 · Clipboard.** Show a contextual copy/cut indicator with count, destination and a way to inspect or clear the file clipboard. Respond to compatible external clipboard changes. Keep cut items visibly marked. Support Copy Names, Copy Paths, Copy Relative Paths with explicit base, Copy File URLs and Paste as Symbolic Links where supported.
- [ ] **8.6 · Content drops.** Prefer actual file URLs over alternate text representations. Offer Save Image as PNG, Save Text as a document and Save Link for appropriate non-file content. Present a suggested editable filename, handle collisions and support undo. Never fetch a dropped remote URL automatically or create executable launchers from plain text. Respect file chooser and read-only restrictions.

**Acceptance.** Gather files from six folders across two windows. Add one twice and add a containing folder. Remove one source, replace another, disconnect one volume and copy the remaining selection. Verify no duplicate work, clear per-item outcomes, no overwritten destination, and unchanged source clipboard. Drag the result into a test app. Verify that clearing and closing restore only deliberate pins. Shell integration waits for Phase 17.

<a id="phase-9"></a>
## 6. Phase 9 · Preferences, command palette and shortcuts

- [ ] **9.1 · One action registry.** Define stable action ID, translated name, synonyms, icon, scope, default shortcuts, availability predicate, disabled reason, target resolver, confirmation policy and executor. Migrate existing actions in groups. Menu, keyboard, palette and plugin activation must agree on destination, permissions and undo. Resolve the active context again before execution.
- [ ] **9.2 · Preferences.** Provide a searchable settings window with keyboard navigation, category reset, per-setting reset, clear defaults and live previews where reversible. Provide an explicit Apply step for migrations, permission grants or destructive cache clears. Persist compatible changes once and broadcast them to other windows. Expose settings only when their backing feature exists.
- [ ] **9.3 · Command palette.** Offer `Ctrl+Shift+P` if available. Rank exact and prefix matches before fuzzy matches. Show shortcut, scope and disabled reason. Arrow keys navigate, Enter invokes once and Escape restores focus. Confirm destructive actions normally. Never treat the query as a shell command.
- [ ] **9.4 · Keymap.** Support Anarchy default, Vim/Yazi-inspired, Finder, Windows Explorer, Commander and Custom profiles. Allow multiple bindings, unbinding, restoring defaults and conflict diagnostics per overlapping scope. Show the effect of changing profiles before applying. Single-letter commands require an explicit modal profile so default type-to-filter remains intact.
- [ ] **9.5 · Context menus.** Support reordering, grouping, hiding optional items and resetting the arrangement. Preserve essential recovery actions. Hide irrelevant actions and redundant separators. Limit nested menus. Keep command IDs stable across translations and plugin reloads.

| Preferences category | Controls to provide as their phases land |
| --- | --- |
| General and navigation | Startup, restoration, click policy, tabs, column focus, hover peek and linked panes |
| Appearance and views | Desktop theme, icon overrides, density, transparency, labels, per-folder views, zoom, list columns and preview behavior |
| Sidebar and Shelf | Sections, custom labels, visibility, pin persistence, clear actions and optional shell integration |
| Search and privacy | Default scope, indexing roots, exclusions, caps, history, recent items, thumbnails, tags, clear/export options |
| Files and transfers | Conflict defaults, queue policy, verification, completion alerts and confirmation choices |
| Quick Look | Formats, metadata, autoplay, external tools and cache limits |
| Network and sharing | Saved servers, explicit reconnect, LocalSend display name, download destination and visibility |
| Keyboard and actions | Profiles, shortcuts, menu editing and palette |
| Plugins and advanced | Providers, permissions, logs with redaction, diagnostics and reset |

**Acceptance.** Bind one action two ways, create a conflict, resolve it and reset one category. Invoke the same action through the palette, context menu and shortcut in a split. Confirm identical targets. Switch language or layout and restart. No lost settings, duplicate bindings or editor shortcut theft.

<a id="phase-10"></a>
## 7. Phase 10 · Ranked search, tags and smart folders

### Search pipeline

- [ ] **10.1 · Scopes.** Keep instant filtering here and recursive searching below. Add Home, selected local roots, chosen drives and explicit remote scope. Let users change scope without losing the query. Preserve the separate path field. The chooser remains bounded to its intended locations.
- [ ] **10.2 · Ranking.** Prefer exact basename, stem, prefix, word boundary, substring, ordered fuzzy and then path-only hits. Break ties by match quality, shallower relative path, natural filename order and stable full identity. Preserve the user's explicit sort override. Highlight matching spans correctly in Unicode. Keep the selected identity stable while higher-ranked results stream in.
- [ ] **10.3 · Streaming.** Return usable batches while work continues. Cancel superseded queries on every edit or navigation. Display scope, progress, result count, inaccessible roots and a clear partial-results indicator. Replace the silent ceiling with a visible limit and Continue or Refine action. Never imply that an interrupted scan found all matches.
- [ ] **10.4 · Indexing.** Keep on-demand traversal available. Persistent indexing requires opt-in roots, visible build progress, pause, rebuild, remove and clear. Subscribe to change events and recover from missed events with scoped reconciliation. Exclude pseudo-filesystems, trash, caches, nested mounts, hidden content and remote roots by default. Make ignore files and exclusions configurable. Handle loops, moved roots and offline drives. Do not follow symlinks recursively by default.
- [ ] **10.5 · Content.** Start with bounded plain-text and source files. Skip binary, oversized and unreadable files with a summary. Show line number and an escaped snippet. Search document formats only through safe extractors available in Phase 12. Avoid persisting file contents, queries and snippets by default.

### Query contract

Whitespace combines clauses with AND. A comma inside a type, extension or tag filter means any listed value. A leading minus excludes a clause. Double quotes preserve spaces. Show malformed recognized filters inline with a correction. Preserve literal filenames containing a colon by treating unknown prefixes as plain text. A graphical filter editor and the query field must round-trip without losing values.

| Query | Meaning |
| --- | --- |
| `beach ext:jpg,png` | Existing name matching restricted to the listed extensions, case insensitive |
| `type:video -ext:mov` | Video MIME family excluding MOV |
| `size:>1GB` or `size:<=512MiB` | Decimal and binary units differ. Unknown folder sizes do not satisfy numeric comparisons. |
| `modified:today` or `created:last-week` | Local calendar boundaries. Last week means the previous calendar week. Unknown creation time is never substituted silently. |
| `tag:work` or `tag:"To Review"` | Match assigned tag identity through the current display name |
| `path:"Projects/Anarchy"` | Match a path component sequence within scope |
| `content:"hello world"` | Explicit content search |
| `is:empty` | Zero-byte file or confirmed empty folder. Permission errors mean unknown. |
| `is:duplicate` | Confirmed duplicate groups. Enable after Phase 13 provides comparison. |
| `type:image size:>5MB -tag:reviewed` | Combine independent rules |

- [ ] **10.6 · Tags.** Support multiple user-named tags per item, seven editable theme-aware starter colors, text labels, batch assignment, drag to tag, merge, rename, remove and undo. Removing a tag never deletes a file. Give every tag a stable ID independent of name and color.
- [ ] **10.7 · Tag storage.** Default to local user metadata keyed by stable volume and file identity with change validation and a path fallback. Track moves performed by Stash. Offer portable extended attributes on explicitly enabled, supported filesystems. Never change files just by browsing. Explain how copies inherit tags and how to handle unavailable storage or conflicts. A replacement at the same path must not inherit stale private tags.
- [ ] **10.8 · Smart folders.** Save a name, query, roots and sort, never a duplicate file list. Include examples for recently downloaded items, screenshots, large files, recently changed projects, untagged photos and duplicates when available. Refresh visible collections on changes. Support edit, pin, duplicate and delete definition. Show origin paths and Reveal Original. A destructive action must name the real files. Removing a collection only removes the saved rule.

**Acceptance.** Check quoted paths, Unicode, exclusions, time boundaries and mixed units against known fixtures. Search past 1,000 matches and distinguish partial from complete results. Rename and replace tagged files. Remove an index root, disconnect a drive and clear search history. Verify that excluded roots were never crawled, removed metadata does not reappear and live typing remains responsive.

<a id="phase-11"></a>
## 8. Phase 11 · Sidebar and appearance

- [ ] **11.1** Create, rename, collapse, hide, reorder and remove custom sections. Move bookmarks by dragging or keyboard menu actions. Offer Move to Section, Move Up, Move Down, Rename Display Label and Reset. Removing a section offers moving its bookmarks to Pinned or removing references. Never touch underlying files.
- [ ] **11.2** Support pinned individual files, folders, saved searches, tags and safe network references. Represent them by stable IDs. Keep standard local folder bookmarks compatible with the existing shared bookmark format. Store app-only grouping separately. Deduplicate equivalent targets without merging distinct aliases incorrectly.
- [ ] **11.3** Allow hiding default locations and restoring them. Preserve Home, Pinned, Recents, Trash, Network, LocalSend, devices and plugin sections through upgrades. Display disconnected shares with an explicit reconnect action. Group volumes beneath a physical device and show available space where the data is known.
- [ ] **11.4** Provide compact, standard and comfortable density, an optional icon-only sidebar, configurable toolbar and status bar, per-view zoom, list field visibility and ordering, thumbnail backgrounds and distraction-free mode. Hidden chrome must have an obvious way back.
- [ ] **11.5** Resolve icons in this order: deliberate per-item override, explicit Stash pack or live desktop selection, pack inheritance, then Stash fallback. Preserve semantic plugin marks and file thumbnails. Allow safe local image or SVG overrides and folder colors. Preview and reset them. Do not execute embedded content or fetch remote resources. Custom labels and colors stay local unless explicitly exported.
- [ ] **11.6** Resolve folder preferences from explicit folder override, then the active view's default, then global defaults. Allow clearing an override. Honor live desktop colors, font, corner radius, scale, transparency, contrast and motion. Keep the default experience visually restrained.

**Acceptance.** Reorder with mouse and keyboard, move a bookmark between sections, edit shared bookmarks externally, then disconnect a drive and restart. Restore defaults without deleting a user bookmark. Check a custom pack with missing icons, RTL, long names, large text and a narrow split. Hidden dismiss buttons must never receive clicks.

<a id="phase-12"></a>
## 9. Phase 12 · Quick Look and archives

- [ ] **12.1 · Interaction.** Space toggles Quick Look. Arrows step between files without reopening the window. `I` toggles metadata when focus permits. Offer fullscreen, detach, Open With, zoom, fit and reset. Allow preserving zoom for compatible adjacent images. Keep media controls and text selection usable. Opening an automatic preview must never take focus from the file list.
- [ ] **12.2 · Loading.** Show a cached thumbnail or lightweight metadata first. Cancel stale requests. Bound time, bytes, dimensions, expanded data and concurrency. Decode complex formats in restricted helpers. Block scripts, active HTML, macros, embedded network loads and implicit external tools. A helper crash leaves the file manager usable and produces a clear fallback.
- [ ] **12.3 · Formats.** Implement the core rows first. Extended formats use optional providers with capability checks. For missing support show useful metadata and Open With. Never silently install a decoder or upload content.

| Group | Required behavior when supported |
| --- | --- |
| Core images and RAW | Pan, zoom, rotate preview, dimensions, animation controls, EXIF, camera and color information. Use embedded RAW previews where available. Keep GPS hidden until requested. |
| Core audio and video | Artwork, duration, seeking, waveform, timeline thumbnails, tracks, codec, bitrate and subtitles. Autoplay off by default. Pass playback position to compatible external players only. |
| Core PDFs and documents | Page navigation, thumbnails, zoom, search across pages and selectable text where available. Render Markdown with a source toggle. Static HTML excludes active content. |
| Core text and data | Syntax highlighting, line numbers, find, encoding fallback and bounded large-file viewing. CSV supports a scrollable table. JSON supports a collapsible tree. |
| Core folders and archives | Folder summary and cancellable storage breakdown. Archive member hierarchy, sizes, search, preview and selective extraction. |
| Extended creative formats | Font samples with editable text, size and weight. SVG zoom. Rotate and zoom STL, OBJ, GLB, glTF and optionally 3MF within geometry limits. |
| Extended technical formats | Safe Office previews, disk image partition summaries, executable format and architecture, permissions and metadata without execution or automatic mounting. |

- [ ] **12.4 · Archive browser.** Space previews a local archive. Enter inside the preview enters a folder or previews a member. Back moves up within the archive. Preserve the existing explicit Extract command. Provide Extract Selected and supported drag-out. Keep browsing read-only. Request credentials only when needed and never persist archive passwords. Do not unpack everything for a listing.
- [ ] **12.5 · Archive boundaries.** Reject absolute paths, traversal, escaping links and special device entries. Keep extraction inside the chosen directory even under symlink races. Handle duplicate destinations explicitly. Limit depth, entries and expansion. Use private temporary storage and clean it on cancel, crash recovery and completion.

**Acceptance.** Step rapidly across a folder containing a huge image, malformed PDF, video, Unicode source file, encrypted archive and unsupported format. Verify correct identity after each change, no network access, no stale audio and no focus theft. Extract two nested members and confirm an unsafe member cannot write outside the temporary destination.

<a id="phase-13"></a>
## 10. Phase 13 · Operations center and advanced actions

- [ ] **13.1 · Ownership.** Present one process-wide job list across windows using the current file engine. Keep a compact progress entry in the normal window and a detailed panel with active, queued, attention-needed, failed and completed groups. Record job ID, initiating page, sanitized source summary, explicit destination, progress, timing, result and recovery actions. Avoid displaying private paths in desktop notifications.
- [ ] **13.2 · State.** A queued job enters preparing, running and then completed, partially completed, failed or cancelled. Running can pause at safe boundaries or wait for a decision. Cancellation is a request until cleanup finishes. Show phase and file count while totals are unknown. Show accurate bytes, smoothed rate and ETA when meaningful. Never simulate progress or show success before the destination commits.
- [ ] **13.3 · Controls.** Offer pause and resume only when supported, queue reordering subject to dependencies, cancel, clear waiting, retry failed items, reveal destination, copy error details and dismiss history. Keep completed history session-local by default. Retry rechecks identity, conflicts, space and permissions. Avoid duplicate work on already successful items.
- [ ] **13.4 · Conflicts.** Show source and destination side by side with path, size, modification time, type and a preview where safe. Offer Skip, Keep Both, Rename, explicit Replace, compatible folder merge and Cancel. Apply to All is scoped to this operation and conflict class. Distinguish merging from replacing a directory. Never silently switch between the two.
- [ ] **13.5 · Close and recovery.** On last-window close with active work, offer Keep Open, Continue in Background when the job can remain reachable, or Cancel Work. Ensure a way to reopen pending decisions. Restore no destructive work automatically after a crash. Explain partial output, preserve committed successes and clean only temporary files owned by the job.
- [ ] **13.6 · Advanced actions.** Add New Folder with Selection, Copy To and Move To with recent destinations, symlink and hard-link creation with capability checks, directory structure only, optional preservation of times and permissions and optional copy verification. User-facing checksum actions use established system or Qt implementations. Offer per-file verification failures and retry.
- [ ] **13.7 · Batch rename.** Extend the existing dry run with regular expressions, case transforms, start and step numbering, metadata tokens and per-row exclusion. Validate the complete plan before touching files. Cover extension preservation, case-only renames, cycles, duplicate outputs and changed inputs. Keep undo accurate for partial results.
- [ ] **13.8 · Comparison and duplicates.** Compare by relative path, type, size and time, with optional content verification. For duplicates group by size, narrow candidates by established fingerprints and confirm exact equality before offering removal. Distinguish hard links from separately allocated copies. Present a review list. Never select every copy for deletion or automatically synchronize changes. Make repeated scans cancellable.

**Acceptance.** Exercise cross-volume moves, permission loss halfway through, destination disconnect, full disk, case-only renames, colliding folder merges and cancellation during verification. Confirm that originals survive incomplete moves, retry touches only unfinished work and undo never replaces a newer unrelated file. Close a tab and then the final window with an outstanding conflict.

<a id="phase-14"></a>
## 11. Phase 14 · Properties, storage and devices

- [ ] **14.1** Provide a resizable Properties dialog reachable from the file menu and palette. General shows name, location, icon, type, logical size, allocated size, available timestamps and association. Show missing data as unknown. Editing a name, default app or icon calls the existing action and reports failure accurately.
- [ ] **14.2** Show owner, group, permissions, link target, ACLs and extended attributes when supported. Distinguish effective access from mode bits. Keep unsupported fields read-only. Preview the scope of a recursive permission change and ask explicitly. Do not traverse symlinks or mount boundaries implicitly.
- [ ] **14.3** Details includes media metadata, checksums and tags. Multi-selection shows mixed values, combined totals and file and directory counts. Deduplicate overlapping directory trees. Compute expensive totals asynchronously with cancel and partial-result indicators.
- [ ] **14.4** Group partitions by physical drive. Expose filesystem, mount location, capacity, used/free space, read-only state, app-local display labels and accurate capabilities. Never relabel a filesystem through the display-name editor. Distinguish eject, unmount, lock, power off and safely remove. Explain busy volumes and offer to reveal known blockers. Do not forcibly kill applications.
- [ ] **14.5** Use existing user-session volume services for encrypted unlock, authorized local mounts, compatible ISO mounting, Android MTP, supported iPhones and cameras. Handle locked phones, missing providers, absent trust, unplug and reconnect. No stored unlock secrets. Never promise unsupported device actions.
- [ ] **14.6** Extend existing USB image writing with target identity, model, capacity, removable status, source size and optional read-back verification. Reject protected and ambiguous targets. Recheck identity immediately before writing. Require deliberate destructive confirmation. Separate written, verified, failed and cancelled outcomes. Add an on-demand disk usage breakdown with visible scan scope and progress.

**Acceptance.** Use simulated volume events or disposable VM fixtures. Exercise mixed permissions, locked and read-only volumes, an unplugged device and two similar drive names. Confirm that a changed target blocks writing. Never use a real user disk for a destructive test.

<a id="phase-15"></a>
## 12. Phase 15 · Developer workflows

- [ ] **15.1 · Git.** Make repository detection optional and asynchronous. Provide repo and branch indicators, modified, added, deleted, untracked, ignored and conflict states, a sortable status column, read-only diff preview, repository-relative paths, open in editor and open sanitized remote URL. Initialize only on explicit request. Never run automatic fetch, checkout, submodule initialization, hooks or external diff programs during browsing.
- [ ] **15.2 · Efficiency.** Query once per visible repository, coalesce watcher events, bound output and cancel obsolete work. Parse filenames losslessly. Avoid scanning the whole disk, unrequested remote filesystems and every submodule. Handle unborn branches, detached HEAD, worktrees, ignored folders and missing Git.
- [ ] **15.3 · Terminal.** Offer a separately enabled terminal drawer using a maintained, distributable terminal component. Preserve external Open Terminal Here. Start at the resolved directory. Keep sessions attached to stable tab identities. Dragging paths inserts safely quoted text without executing it. Never inject a directory command into an active program.
- [ ] **15.4 · Synchronization.** Optional directory following requires a reliable idle-shell signal. Bidirectional sync requires explicit opt-in and a loop guard. Treat shell-reported paths as untrusted. Keep the existing directory when a target is unavailable. Hide the drawer without terminating a running process. Confirm closure of a live session and provide an external terminal fallback.

**Acceptance.** Use a temporary repo containing unusual filenames, ignored entries, a worktree and a large diff. Rapidly change tabs during refresh. Verify no automatic network activity. In a disposable terminal run a foreground command, switch directories and close the tab. Confirm no injected command or silent session loss.

<a id="phase-16"></a>
## 13. Phase 16 · Plugin management and integrations

- [ ] **16.1 · Compatibility.** Extend [the existing plugin contract](../../../stash/docs/plugins.md) with versioned capabilities. Continue loading existing supported manifests. Do not add a second incompatible framework. New capabilities include previews, commands, badges, metadata, sortable columns, sidebar sources, sharing providers and background jobs.
- [ ] **16.2 · Manager.** Show origin, version, requirements, configuration, enabled state, requested access, last error, retry, disable, update and remove. Provide a local installation path and review before activation. Keep untrusted downloads disabled. Verify package provenance using established facilities. A failed update leaves the prior working version usable.
- [ ] **16.3 · Trust.** Distinguish unrestricted local scripts from providers with enforced confinement. Explain actual access before granting it. Do not describe a manifest declaration alone as sandboxing. Limit data sent to the current action's scope. Require deliberate approval for expanded access. Keep secrets in a system credential store. Never source shell code from a file's metadata.
- [ ] **16.4 · Lifecycle.** Apply changes live when safe. Remove provider actions, watchers, processes, menus and cached output on disable. Handle provider exits, malformed responses, timeouts, repeated errors, oversized output and missing dependencies. Browsing must remain usable. Redact sensitive details from logs.
- [ ] **16.5 · Provider roadmap.** First expose existing Dropbox, Tailscale, LocalSend and Transcode features clearly. Then evaluate KDE Connect, Syncthing, Nextcloud, Google Drive, OneDrive and rclone through existing user services. Track each as a separate provider with an explicit scope, installation story, authentication, offline state, cancellation and test fixture. A listed idea is not a requirement to build a proprietary sync engine.
- [ ] **16.6 · Sharing polish.** Add user-chosen LocalSend alias, receive destination, trusted-network guidance, explicit visibility state and session controls. Preserve approval for incoming files, certificate matching, safe paths, collision handling and transfer cancellation. Distinguish the native workflow from launching the external app. Verify against an independent client using the [LocalSend protocol](https://github.com/localsend/protocol).

**Acceptance.** Run existing plugin fixtures. Install a harmless local fixture, reject access, change preferences, disable during a request and attempt a malformed update. No stale actions, orphan jobs, silent grants or blocking errors. Real third-party accounts and transfers require separate user authorization.

<a id="phase-17"></a>
## 14. Phase 17 · Desktop integration and polish

- [ ] **17.1 · Shelf integration.** Add an optional shell card or dock target using a versioned user-session interface. Stash owns the collection. The shell consumes events, shows a subtle nonempty indicator, supports standard drag-and-drop and provides explicit actions. No polling, duplicate databases or automatic startup merely to display an empty badge.
- [ ] **17.2 · Launcher and clipboard.** Publish opt-in scoped file search results, Reveal in Stash and explicit Add to Shelf from supported clipboard and capture surfaces. Never index clipboard contents or collect screenshots without user intent. Preserve typed queries locally and honor exclusions.
- [ ] **17.3 · Notifications.** Surface aggregated long-running progress and actionable failures through existing desktop mechanisms. Avoid notification storms and private filenames on locked screens. Open the matching job by stable ID. An obsolete notification must not act on a different job.
- [ ] **17.4 · Session and defaults.** Confirm external file-manager requests, portal integration, window placement, URI handling and session restore coexist. Verify multiple windows, unusual scaling, light/dark themes and desktop animation changes without restarting. Preserve normal functionality when the shell, optional service or provider is unavailable.
- [ ] **17.5 · Product review.** Remove duplicated actions and obsolete labels, improve empty states, check every shortcut against help, document recovery paths, review cold-start and idle budgets, and update the user manual. Keep optional features independently disableable.

**Acceptance.** Exercise a shell restart while Stash remains open and an app restart while the shell remains open. Verify one collection, no unexpected processes at idle, no duplicated events and graceful degradation. Run relevant shell tests from `reynard/`. Follow the repository's VM rules for graphical acceptance tests.

## 15. Deliberately outside the default build plan

- A separate terminal file-manager application, GPU splash animation, standalone theme marketplace and independent application updater.
- Running the GUI with elevated privileges, automatically mounting every server, automatic uploads, scanning every drive at login or collecting usage telemetry.
- A full media editor, unrestricted web browser inside preview, general-purpose Git client or background cloud synchronization daemon.
- Any binding that takes over an existing shortcut without a documented migration or an explicitly selected profile.

<a id="verification"></a>
## 16. Verification and release criteria

### Build and focused tests

Run from the repository root on a suitably provisioned development machine or in an isolated build environment. Inspect `stash/CMakeLists.txt` and `stash/packaging/build.sh` for dependencies. Use an ordinary unprivileged test user with a writable build directory and disposable home, configuration, cache and data locations. Keep build and test logs outside the repository. The examples below are separate commands for relevant changes, not a mandatory full run on every edit.

```bash
git status -sb
git log -1 --oneline
cmake -S stash -B stash/build -DBUILD_TESTING=ON -DCMAKE_BUILD_TYPE=Release >/tmp/stash-configure.log 2>&1
cmake --build stash/build --parallel 4 >/tmp/stash-build.log 2>&1
ctest --test-dir stash/build -N >/tmp/stash-test-list.log 2>&1
```

Check each exit status and inspect its log before proceeding. Qt tests use the offscreen platform. CTest sets this for the registered Qt binaries. When invoking them directly, set it explicitly. The LocalSend tests require Python 3, aiohttp and OpenSSL. The initial Phase 7 focus is navigation and chooser behavior.

```bash
QT_QPA_PLATFORM=offscreen stash/build/test_ui \
  viewButtonsSplitPaneAndSearchInteraction \
  columnsNavigationPopulatesSynchronouslyWithoutRowZeroFlash \
  columnsKeepActiveColumnVisibleInNarrowAndMediumViewports \
  columnDividersRememberDraggedWidths \
  narrowChooserColumnsRespectZoom \
  keyboardNavigationHidesMouseHoverAndMouseHidesKeyboardHighlights \
  >/tmp/stash-phase7-ui.log 2>&1

QT_QPA_PLATFORM=offscreen stash/build/test_theme_chooser \
  chooserKeepsBothColumnsVisibleAtLargeTextScale \
  modalAndChooserTypingGateWindowAndPaneShortcuts \
  >/tmp/stash-phase7-chooser.log 2>&1
```

| Change | Existing targets to extend or run as appropriate |
| --- | --- |
| Windows, tabs, input, layout, dialogs, routing | `test_ui`, `test_theme_chooser` |
| Folder models, search, selection, clipboard, jobs, undo | `test_fileops`, `test_ui` |
| Sidebar, disks, remote servers and credentials | `test_places_disks` |
| Media, thumbnail providers and previews | `test_media`, `test_ui` |
| Provider and sharing contracts | `test_plugins`, `test_nearby`, `test_places_disks` |
| Counted strings or catalogs | `test_i18n` |
| Broad application integration at a suitable milestone | `ctest --test-dir stash/build --output-on-failure >/tmp/stash-integration.log 2>&1` |

- Add tests for regressions that matter. State the failure being caught. Exercise real behavior rather than grepping the code or asserting a stub's output. Extend the closest existing suite. Use small deterministic fixtures and signal-based synchronization.
- Capture the entire output of each run before reading it. Never pipe a test straight into a filter. Rerun after relevant changes only. For failures in untouched areas, establish a baseline once in an isolated worktree, record the revision and do not conceal failures by weakening checks.
- Scope desktop tests according to [Reynard testing](../../../reynard/docs/testing.md). A Stash-only change does not require the entire desktop suite. Run the appropriate desktop suite when shared desktop infrastructure changes.
- All visible UI, including one-off launches, must run inside `reynard/test/headless` on a live development desktop. For example, invoke `reynard/test/headless /absolute/path/to/isolated-stash-scenario >/tmp/stash-visual.log 2>&1` with a prepared scenario that sets disposable user paths, launches the checkout binary, exercises the behavior, captures evidence inside the nested session and closes only its own processes. The scenario path is a placeholder. Never fall back to the live compositor. If nesting fails, report the blocker.
- Use temporary folders and private network fixtures. Never expose a test listener to a real LAN, mount a user's share, empty the user's Trash or send a real file to another person during unattended verification.
- Capture before and after stills and inspect the actual running UI. For movement record a short 60 fps sequence, inspect a frame montage and inspect the settled states. Check rapid reversals, cancellation and reduced motion. Keep captures outside Git. Record evidence locations in the handoff.

### Visual and reliability matrix

| Dimension | Minimum coverage for affected behavior |
| --- | --- |
| Geometry | 720×460 minimum, 875×600 chooser, 1280×800 regular, wide display, narrow split and stacked split |
| Scaling | 100%, 125%, 150% and 200% text where supported, integer and fractional output scaling, independent row or grid zoom |
| Appearance | Light, dark, high contrast, desktop pack, missing icon fallback, Papercraft, Symbolic, animations enabled and disabled |
| Input | Keyboard only, mouse, touchpad, drag cancellation, selection modifier combinations, IME editing, RTL and long translated strings |
| Files | Empty, one item, thousands, very long and unusual names, hidden files, symlinks, nested paths, read-only and inaccessible folders |
| Faults | Disconnect, slow I/O, full destination, deleted selection, malformed state, interrupted jobs, missing optional providers and app restart |

### Performance contract

Use the same fixture, build type, hardware and cache policy for comparisons. Record baseline commit, candidate commit, host, filesystem, display scale and measurement method. Time cold and warm launches separately. Keep application startup, time to first usable listing, first search match and full scan distinct. Report observed results honestly. Flea's published benchmarks are methodology references, not Stash measurements.

- Use 10,000-item and 100,000-item local fixtures for browsing and selection. Use a disposable million-entry tree for the indexing milestone. Never generate large fixtures in a real user directory. Benchmark scripts must check available space and clean their own fixtures.
- Measure input to first visible response, search relevance on a fixed query set, scroll frame times, thumbnail latency, memory across 1, 10 and 30 tabs, cancellation latency and idle CPU, wakeups, handles and child processes. Cover a deliberately slow or disconnected test mount where available.
- Design targets are visible feedback within 100 ms for ordinary local commands and no stale visible results after a superseding request. At 60 Hz the frame budget is about 16.7 ms. At 120 Hz it is about 8.3 ms. Expensive work may outlive those budgets, but interaction must remain responsive.
- Target no new periodic process launches in an idle window. Investigate reproducible startup, steady-memory or first-result regressions above 10% against a comparable baseline. Use a defined benchmark series with identical samples, distinct from rerunning correctness tests. Record exceptions with their measured trade-off. These are proposed review thresholds, not claims of existing guarantees.

### Definition of done

- [ ] The assigned requirement IDs and acceptance scenarios work in the running application, including error, cancellation and empty states.
- [ ] Existing keyboard, chooser, theme, file safety, plugin and packaging contracts are intact. Any compatibility change is explicit and documented.
- [ ] Relevant tests pass or independently reproduced baselines and concrete blockers are listed. Required unverified behavior remains labeled unverified.
- [ ] The implementation includes necessary migrations, state cleanup, dependency declarations, help, translations and documentation.
- [ ] Review `git diff --check`, the staged diff, commit history and final working tree. Preserve unrelated user edits. No generated files, private paths, secrets, screenshots or test fixtures are committed accidentally.
- [ ] Report the phase boundary. Do not advance beyond the assignment, change packaging pins or publish.

### Suggested completion report

```text
Phase and requirement IDs delivered
User-visible changes and how to try them
Important defaults, migrations and compatibility decisions
Test targets, results, logs and visual evidence
Performance observations and remaining verification gaps
Known pre-existing failures and any new blockers
Commits and working tree state
Next unstarted phase
```

## 17. Reference material

These are sources for design comparison. The behavioral decisions above govern Stash. Upstream features and shortcuts can change independently.

- [Strata feature overview](https://github.com/lgse/strata#features) and [keyboard, tab, Shelf and destination rules](https://github.com/lgse/strata/blob/main/docs/keyboard-navigation.md).
- [Strata content drops](https://github.com/lgse/strata/blob/main/docs/content-drops.md), [keymap](https://github.com/lgse/strata/blob/main/docs/keymap.md), [custom actions](https://github.com/lgse/strata/blob/main/docs/custom-actions.md) and [plugins](https://github.com/lgse/strata/blob/main/docs/plugins/README.md).
- [Flea feature overview](https://github.com/thisisgm/flea#readme), [Shelf](https://github.com/thisisgm/flea/blob/main/shelf/README.md), [icon packs](https://github.com/thisisgm/flea/blob/main/docs/icon-packs.md), [plugins](https://github.com/thisisgm/flea/blob/main/PLUGINS.md) and [benchmark methodology](https://github.com/thisisgm/flea/blob/main/docs/benchmarks.md).
- [Repository rules](../../../AGENTS.md), [Reynard hotkey planes](../../../reynard/manual/10-hotkeys.md), [Stash source](../../../stash/src/), [Stash tests](../../../stash/tests/) and [packaging](../../../stash/packaging/build.sh).
