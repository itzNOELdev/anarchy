# Upstream review

How far each upstream has been reviewed, and what was found worth taking but isn't ported yet. "Reviewed" means every commit up to that one was sorted, not that it was ported: the lists below hold what is left. Tick a commit once it is in, or remove it once it is decided against. The next review starts at the commit in this table.

Last review: 2027-01-01. The fixes were checked line by line against Reynard's code and aren't in it; the features were compared with Reynard's own. Read a commit in full before porting it.

| Folder | Upstream | Reviewed through | Its date | Fixes to port | Features |
| --- | --- | --- | --- | --- | --- |
| `reynard/` | omacom/omarchy | `3be3a61d7` | 2026-12-31 | 134 | 52 |
| `albino/` | omacom/aether | `201b7e072` | 2026-12-29 | 5 | 0 |
| `stash/` | omacom/folio | `b61280429` | 2026-12-31 | 5 | 1 |
| `warren/` | omacom/gliff | `2f5a49a19` | 2026-12-27 | 5 | 0 |
| `lure/` | WhySoBad/hyprland-preview-share-picker | `0ebcd56f4` | 2026-12-26 | 1 | 0 |
| `collar/` | omacom/omarchy-hyprland-titlebars | `06ca206db` | 2026-12-29 | 4 | 8 |
| `burrow/` | omacom/omarchy-screensaver | `42cc1e001` | 2026-12-28 | 2 | 1 |
| `rouse/` | omacom/omarchy-splashd | `d2a72b4bd` | 2026-12-31 | 1 | 4 |
| `snare/` | omacom/omasnap | `79580dc2b` | 2026-12-31 | 1 | 0 |
| `pelt/` | omacom/owe | `f02d96518` | 2026-12-28 | 12 | 0 |
| `den/` | ipkalid/omarchy-settings | `02efa3f4e` | 2026-12-15 | 0 | 0 |
| `moult/` | kossLAN/qtengine | `bea72c9c4` | 2026-12-17 | 0 | 0 |
| `dook/` | omacom/ttfx | `14ed27425` | 2026-10-25 | 0 | 0 |
| `kit/` | omacom/omarchy-tiny-background | `0a869abb3` | 2026-11-29 | 0 | 0 |
| `kit/` | omacom/omarchy-tiny-launcher | `b210a2540` | 2026-12-04 | 0 | 0 |
| `kit/` | omacom/omarchy-tiny-status | `e4a1669ce` | 2026-12-03 | 0 | 0 |

`mask/` and `perk/` are Reynard's own code and take nothing commit by commit from omafaze or hypr-dynamic-cursors.

## Compared with ours

| Area | Reynard is | What to do |
| --- | --- | --- |
| Dock that shrinks to fit | better: it counts the Trash and has the wave | nothing; `17bdf5477` dropped |
| Minimizing | worse: refused while the dock is off, and Alt+Tab and the overview leave minimized windows out | let the dock come out for them (`6e3ac62e1`) and list them in Alt+Tab and the overview; replaces `a9604ea31`, `a3dc8c770`, `f2c3225b6`, `6660ce4f7`, `42dea1a9b` |
| Dictation | better in models, graphics card and settings; worse in having no pause for music, live typing or names from the window | offer Voxtype's own `pause_media`, `duck_media` and word list in Settings first |
| Jill and Omi | better in asking first, undo and memory; worse in having no commands of the user's own | let users add spoken commands, run through Jill's rules |
| Headphones | worse: battery only, in the Bluetooth panel | port `bab544996` |
| Agents' desktop apps | partly there: opens or focuses the app, but not on a chosen account | port the account part of `28a6604f0` and `12ac45b9e` |
| Finding themes | worse: a git address only | a browser of our own list, dark and light aware |
| Fonts | equal: Settings downloads them | list them in the menu too (`9e57289ce`) |
| Lock screen | different: ours has faces, fingerprints and Switch User; theirs lets the user pick a layout | nothing until asked for |
| Splash pictures and image titlebars | left out: they serve Omarchy's retro themes | nothing |

Not needed after reading: `703823e85` and `0449e1074` undo each other, `8f1586fdf` was replaced by `068b151ad`, `8e08ca2cf` and `aae6cbc56` serve a paste our dictation doesn't use, our lock preview and app grid already do `3153eb45c` and `c344dcd84`, and `d1c0f744c` has no effect on an English-only desktop.

## Omarchy

### Fixes, first (37)

**Lock screen**

- [ ] `8ba88f23c` Don't run a full wake for every key on the lock
- [ ] `70eab5ef5` Lock the session even when no screen is connected
- [ ] `7603b11de` Drop the lock timer that polled for a screen
- [ ] `3676af9b0` Retry a pending lock after another plugin releases the session
- [ ] `8dab8cf32` Cancel Omarchy desktop Polkit requests when locking (#19052)
- [ ] `3b026a439` Light the lock screen after a suspend that blanked it (#24407)
- [ ] `a5b91aef1` Zero lockdead_screen_delay during stranded-lock shell restart (#24708)

**Shell crashes**

- [ ] `f7d6bb0ca` Keep notification image effects alive during reloads
- [ ] `8579f3a22` Reanchor Bar and Dock layer-shell surfaces across orientation flips (#23968)
- [ ] `37a4a5771` Replace deprecated Qt.atob calls with a pure-JS base64 decoder (#24762)
- [ ] `5f0baa657` Stop the shell crashing on a right-click at the bar's top-left pixel (#14527)

**Monitors and workspaces**

- [ ] `1ab63cd09` Bring each monitor's workspaces back on Hyprland 0.57
- [ ] `18641b6e6` Give a session's own outputs a block, and hand it back at the next start
- [ ] `ecd4804dc` Clear temporary workspace marks when a physical monitor is recognised
- [ ] `cc8835fd1` Restore saved monitor settings after leaving Mirror
- [ ] `9458c020e` Skip window refocus when lid close leaves no active monitor
- [ ] `825938687` Track pending monitor removals per connector in monitor-workspaces
- [ ] `65f94e7c0` Ignore stale deferred monitor removal timers
- [ ] `65db70a0d` Cancel pending monitor removal when a display arrives on the same connector
- [ ] `24d3a801c` fix(monitors): keep mirroring when Hyprland cannot report outputs
- [ ] `36dd24b9b` Prove stale workspace removal callbacks do not reconcile
- [ ] `a4c78be62` Keep the laptop window in view when closing a mirrored panel
- [ ] `3151a4149` Keep a screen on its own workspaces with the laptop lid closed
- [ ] `25f1cbf0e` Keep a workspace moved to a full monitor on that monitor
- [ ] `be6a83c42` Avoid redundant state-dir mkdir and assert backend classification
- [ ] `b8594c493` Save temporary workspace marks once after assignment
- [ ] `510d75311` Restore returning workspaces into empty persistent workspaces (#24200)
- [ ] `717537383` Keep saved monitor positions when hyprctl eval fails (#25036)

**Agents panel CPU spike**

- [ ] `835cd50e5` Fix 15-minute CPU spike from repeated opencode scans
- [ ] `806b54852` Rebuild opencode cache on file replacement and omit unreadable payloads
- [ ] `fb436ae5d` Reread opencode.db whole on forced scans
- [ ] `984702958` Keep OpenCode scans on one refresh after five minutes
- [ ] `5444d73ae` Keep scan_opencode's two-argument interface
- [ ] `508130fcf` Copy opencode message tables without time_updated whole on sync
- [ ] `9fd2ee791` Keep valid OpenCode tokens when a cached number overflows
- [ ] `8cacf4fdd` Keep valid OpenCode counts beside non-finite token values

**Plugin update loses edits**

- [ ] `8a70cb131` Preserve local edits when a plugin update fails validation (#18152)

### Fixes, next (42)

**Wi-Fi**

- [ ] `7a0e872d9` Reprompt Wi-Fi passphrase on WPA3 network-lost failures (#25365)
- [ ] `0f2a504d0` Network popover: name a missing Wi-Fi adapter instead of NOT CONNECTED (#22330)
- [ ] `91cc81748` Join OWE transition-mode Wi-Fi without asking for a password (#22056)
- [ ] `790d42cab` Show the selected WEP key and treat OWE networks as passwordless (#25082)
- [ ] `71b1963b0` Fail omarchy-restart-wifi when radio changes are rejected (#24930)
- [ ] `96a5e852a` Keep colons and iw field labels intact in omarchy-network-status (#24599)
- [ ] `ec2063055` Skip the second saved profile lookup when joining a new Wi-Fi network (#23927)
- [ ] `bb56fd4da` Preserve spaces in Wi-Fi passphrases (#22937)
- [ ] `60a48b100` Ignore absent batteries when choosing Wi-Fi power save (#25383)
- [ ] `ae740ff85` Keep Wi-Fi rows and the passphrase prompt in place while scans come in (#24571)

**Notifications**

- [ ] `6c79b0d6a` Collapse idle notification overlay to 1x1 to avoid empty Glassy blur
- [ ] `e7ed59e21` Prefer the notification sender's PID when matching urgent windows
- [ ] `49161bd3b` Match urgent windows by the notification's desktop entry
- [ ] `ab26ae19c` Fix notifications placements binding loop (#20926)
- [ ] `4b6393720` Let clicks on replayed notifications reach the app that sent them (#24955)
- [ ] `62ee918ad` Fit the notification progress bar to the card's corners (#25579)
- [ ] `52aff68f8` Keep Hyprland from animating the notification window (#25604)

**Sound**

- [ ] `c799b4927` Align the audio panel on one row inset (#24754)
- [ ] `ac58d0a81` Fall back to volumeSinkName when defaultAudioSink is null (#24263)
- [ ] `cd697e5ce` Keep volume above 100% when raising it (#24140)
- [ ] `41fa25683` Name a muted output when the microphone is still live (#23884)
- [ ] `2f52e814f` Stop static burst when speaker tuning resumes (#22834)
- [ ] `52d336605` Read zero-padded volume steps as decimal numbers (#24665)
- [ ] `8142446f2` Keep a volume slider in hand when another app starts playing (#25261)

**Dock and windows**

- [ ] `a3dc8c770` Hide titlebar minimize when the dock is off
- [ ] `f2c3225b6` Read dock state without starting a Hyprland child
- [ ] `6660ce4f7` Prepare dock state before Hyprland loads titlebars
- [ ] `42dea1a9b` Keep dock sync from waiting on the login path
- [ ] `a9604ea31` Never minimize a window that nothing can bring back (#24965)

**Screen recording and capture**

- [ ] `ef1c2cd9e` Stop a screen recording whose output folder is gone
- [ ] `a4edeebb4` Honor the recording size limit with wf-recorder (#24322)
- [ ] `589af3386` Exclude covered windows from the screen-recording picker (#12512)
- [ ] `7d1165894` Keep the region picker's take markers out of /tmp (#14590)

**Wallpaper**

- [ ] `319332736` Lift a video-to-video switch's cover once OWE shows the new video
- [ ] `068b151ad` Simplify background validation, factory-reset arg check, and App Grid elision (#24997)
- [ ] `5aa42e595` Defer background reloadVersion bump until transition finishes (#25587)
- [ ] `f68b2d928` Clear the startup cover once the wallpaper is drawn (#25774)
- [ ] `bfe246f95` Accept background filenames beginning with a dash (#24065)

**Clock, battery, wake**

- [ ] `53cc4390e` Keep restart flag cleanup independent of the power worker’s directory (#25514)
- [ ] `e902707ea` Ignore wall-clock jumps in battery usage history (#24142)
- [ ] `2767fadd1` Wake straight up from idle when passwordless login is on (#23511)
- [ ] `27e56f9f5` Resync every WallClock on wake, timezone change, and unlock (#26026)

### Fixes, small (55)

**Menu, picker, overlays**

- [ ] `6f8c649b1` Fix OverlayWindow scaleReady binding loop
- [ ] `210c9f4a1` Keep UHD selectable alongside DCI 4K in the Display panel
- [ ] `cb5b675ba` Wait for the icon index before asking for themed icons
- [ ] `dfbdd4063` Keep Remove rows out of search until Remove is named (#24894)
- [ ] `fb83d6d62` Let scrub clicks honor the slice under the pointer (#25076)
- [ ] `ffcbfd618` Capitalize theme names with accents correctly in the picker (#24387)
- [ ] `06ccfbff3` Fix typo in the plugin clone notification (#24530)
- [ ] `a0db82947` Report LocalSend launch errors when sharing files (#24835)
- [ ] `ab6fc42bd` Wrap the lock screen's fingerprint notice on narrow screens (#25508)

**Glass, Tiny, PiP, apps**

- [ ] `3d252e81d` Keep saved glass settings from turning blur back on in Tiny
- [ ] `8b3efdbe0` Match translated picture-in-picture window titles (#23932)
- [ ] `d102d33c5` Raise Glassy popup blur alpha cutoff to avoid Chromium shadow halos (#22189)
- [ ] `4d6c8218b` Set initial GTK scale from connected monitors (#17214)
- [ ] `9a730509f` Let Chrome's abandoned temp files in /tmp age out again (#23538)
- [ ] `0d3439a90` Keep LocalSend on small screens (#25370)
- [ ] `b1726b97d` Keep the screensaver off while Fortnite is fullscreen (#22185)
- [ ] `c1716a677` Keep unlocked encrypted volumes in the drive mount picker (#25483)
- [ ] `cbee2ef57` Keep browser codec preloads out of yt-dlp downloads (#25578)

**Hardware and locale**

- [ ] `a1aeea6ce` Pin the locale in omarchy-hw-match so matching stays case-insensitive (#25009)
- [ ] `11df60b8a` Normalize hardware and desktop identifiers in C locale (#22920)
- [ ] `2e21b3639` Validate login usernames, next-boot commands, and curated packages in C locale (#22932)
- [ ] `018ababd0` Fix Samsung Galaxy Book Fn+F5 touchpad toggle (#22952)
- [ ] `6e1142bb5` Give MV7+ switch labels the room their switch leaves (#25506)
- [ ] `151c0b175` Reject camera labels that would be cut off at a comment marker (#25081)
- [ ] `19673e9d7` Avoid appending duplicate defaults to large mimeapps lists (#25388)
- [ ] `7696f791b` Retry unavailable DDC displays after the clock moves backwards (#25424)
- [ ] `3516d32e9` Keep linked keyboard settings when replacing old top-row defaults (#25431)

**System stats and local models**

- [ ] `953f67e31` Ignore GPU cap rounding in omarchy system stats memory (#24673)
- [ ] `e6581bf48` Count free carved-out VRAM in omarchy system stats memory (#24674)
- [ ] `a20789dd7` Let local models lock the memory AMD's NPU needs (#24970)
- [ ] `3d6ea86ae` Avoid double-counting guest CPU time in system stats (#23363)

**Agents and themes**

- [ ] `fb413c609` Label tmux split keybindings by divider orientation to match Herdr (#25118)
- [x] `d80234c2f` Preserve camera photo orientation when transcoding (#16554)
- [ ] `6d637839e` Bind application-mode arrow keys in bash inputrc (#22236)
- [ ] `0b60164c1` Ignore disabled providers when selecting the limits refresh interval (#23741)
- [ ] `a8184c077` Only announce theme sync changes when the toggle succeeds (#24719)
- [ ] `9ccf6149c` Keep Exa search replies through SSE notifications and CR line breaks (#24856)

**Command --help and bad input**

- [ ] `e9969677f` Reject surplus arguments in disk speedtest (#24534)
- [ ] `673afb272` Validate the workspace argument in layout-current (#24906)
- [ ] `a838b7413` Refuse out-of-range account thresholds instead of clamping them (#24904)
- [ ] `a31418697` Handle --help/-h in omarchy-notification-dismiss (#24963)
- [ ] `15faa31c1` Reject surplus arguments in omarchy-icons-set (#25110)
- [ ] `1a6f81ce1` Print usage on -h and --help in omarchy-weather-location (#25089)
- [ ] `46e9f4972` Handle -h and --help in omarchy-toggle-idle, animations, and fullscreen-desktop (#25091)
- [ ] `fa781ab7c` Handle -h and --help in omarchy-disk-speedtest (#25092)
- [ ] `127130e86` Print usage for help flags and reject extra arguments in argumentless weather commands (#25094)
- [ ] `502cd23f6` Print usage for -h and --help when running omarchy-refresh-config directly (#25097)
- [ ] `0bc71a1c7` Handle -h and --help and reject unknown arguments in omarchy-hyprland-window-close-all (#25101)
- [ ] `bd15e9ba1` Handle -h and --help in omarchy-agent (#25105)
- [ ] `c03f98e62` Reject extra arguments to omarchy audio output volume (#25111)
- [ ] `ddb65c24f` Print usage and exit 0 for -h and --help in omarchy-menu-select (#25114)
- [ ] `b80dc7851` Print usage on -h and --help in omarchy-agent-account-threshold (#25115)
- [ ] `ac17c8699` Handle help and reject invalid arguments in omarchy-crash-watch (#25121)
- [ ] `412fc7bde` Reject unexpected arguments in omarchy-version commands (#25122)
- [ ] `f21405165` Reject trailing arguments before changing a crash mute (#25470)

### Features that fit (5)

**XWayland on demand**

- [ ] `9c30a0400` Start XWayland lazily on first X11 client (#23553)

**AirPods in sound panel**

- [ ] `bab544996` Add AirPods listening modes and battery to the audio panel (#24676)

**Show pressed keys while recording**

- [ ] `66c87aec3` Add visible hotkeys for screencasts (#25976)

**Dock shrinks, returns for minimized**

- [ ] `6e3ac62e1` Bring the dock out for minimized windows, even when it is off (#24982)

**Menu opens at its button**

- [x] `388c61645` Let the menu open against its button on the bar (#25335)

### Features to decide on (47)

**Agents as desktop apps, sign-in help**

- [ ] `12ac45b9e` Open a requested account's desktop app without switching to it (#24671)
- [ ] `28a6604f0` Move desktop app launching into omarchy agent desktop (#24694)
- [ ] `1e117a474` Pin a new AI subscription's desktop app to the dock, without a terminal launcher beside it (#24659)
- [ ] `e0aac9e9d` Shorten the message when no local model fits
- [ ] `03ffe599d` Say how much memory a local model is short in the agents panel
- [ ] `08cd5a0aa` Default OpenCode to its desktop app (#24895)
- [ ] `930633983` Explain Claude's two sign-ins as they happen (#25883)

**Window list, menu bar, desktop icons**

- [ ] `807c2bf05` Add a window list, menu bar, screen title and desktop icons (#24956)
- [ ] `9f7e1a17c` Keep the menu bar's Edit entries working without the default bindings (#25188)
- [ ] `3058d1eab` Turn active-window into a window switcher with Desktop fallback and divider (#25343)
- [ ] `dbf76ca11` Add Applications entry to the menu bar system menu (#25349)
- [ ] `a7bd23961` Keep the window list's hover and tooltip on the button under the pointer (#25239)

**Theme browser and font list**

- [ ] `2e57e5e56` Browse and install themes from themes.omarchy.org in the theme picker (#12287)
- [ ] `e8e0d2dc7` Open the theme browser with an empty search and close it after an install (#26098)
- [ ] `9e57289ce` Mix downloadable fonts into the main font list (#26097)

**Media tools**

- [ ] `ee07af0d3` Add omarchy media with upscale, transcode and ascii (#24924)
- [x] `ab0883149` Add omarchy media transcribe, for text or subtitles from audio and video (#17698)
- [ ] `0dc0f4f14` Save upscaled images with long filenames (#25369)
- [x] `57f22c914` Preserve literal transcript text in WebVTT subtitles (#25371)

**Themes control shell, lock, sounds**

- [ ] `c922ee156` Let one theme.toml hold a whole theme, with corner shapes, gradients and shadows (#8720)
- [ ] `1a2df9523` Add theme startup sounds (#9058)
- [ ] `9217b59a5` Let a theme bring its own icons, screensaver and fonts (#24990)
- [ ] `385c64455` Let a theme bring a picture for the unlock and shutdown screens (#25004)
- [ ] `0c20725b6` Let theme.toml draw titlebars and a frame around windows (#25166)
- [ ] `f8dd3b898` Let theme.toml set the terminal font (#25190)
- [ ] `f0279df2a` Let a theme arrange the bar, dock and desktop icons (#25194)
- [ ] `6dc04bf43` Let themes style the shell's edges, dock and titlebar font (#25197)
- [ ] `ba91f2d41` Pick how the lock screen looks, and let a theme bring its own (#24989)
- [ ] `376065ab6` Keep a theme's fonts when it goes, and use them in terminals (#25339)
- [ ] `3ebc422ab` Support high-res QOI splash pictures and upgrade Omac OS X splash artwork (#25562)
- [ ] `3add97630` Let themes draw and place more of the shell (#25575)
- [ ] `2dfeeefda` Let themes arrange the lock screen as they do the desktop (#25590)
- [ ] `f74922a64` Let a theme's widgets take the color that stands out from the wallpaper (#25613)
- [ ] `af0efdead` Let a theme's unlock and shutdown pictures move (#25773)
- [ ] `7069871c9` Let a theme style the widgets on the user's own bar (#25816)
- [ ] `2da635d4b` Let a theme put the dock in the bar, and do so in Bound (#25949)
- [ ] `ed9dd1f7e` Keep what users lay over a stock theme.toml (#26021)

**Small extras**

- [x] `d034ad8d5` Move the Google web apps to Install > Service > Google, and add Gmail, Meet and more (#24648)
- [x] `ec6f603f4` Show Mistral's mark for Mistral local models (#24691): Mistral Vibe already has the same mark here, and the launchers per model maker are not ours
- [ ] `1a7edf967` Let the balanced CPU floor follow the smallest core (#19590)
- [x] `9b6fdf937` Pick agent or terminal for the Quake console (#24966)
- [x] `b3334acf7` Pause music while dictating (#25337)
- [ ] `eb1a51d77` Add Install > AI > Service for Claude Code, Codex, and Antigravity (#25693)
- [ ] `b2d88d965` Bypass dm-crypt workqueues on existing NVMe installs (#24423)
- [ ] `ccd22d368` Let the Claude Code service reconnect after a crash or power loss (#25957)
- [ ] `02d2ac686` Enable Turbo permissions for the Antigravity remote-control service (#25793)
- [ ] `5c321fe1a` Keep /tmp on disk instead of in memory (#24521)

## The other apps

### albino (omacom/aether)

- [ ] `3a9287794` Fix: Recover from a theme save that was killed
- [ ] `60bc56235` Fix: Show keyboard focus clearly and fit long translations
- [ ] `83938d2cb` Fix: Clear hidden folders that a killed save leaves
- [ ] `a8fba3fb0` Fix: Keep files outside a theme out of its copies
- [ ] `201b7e072` Fix: Keep junk and private files out of themes and fix small faults

### stash (omacom/folio)

- [ ] `682b39422` Fix: Center list row icons and thumbnails at the smallest zoom (#212)
- [ ] `aefa02b6d` Fix: Draw a file's hover and cursor frame whole at every zoom (#415)
- [ ] `77dbbc9ba` Fix: Guard deferred grid updates after view destruction (#542)
- [ ] `c3274c2be` Fix: Center wide PDF pages when preview opens (#585)
- [ ] `e01caf38c` Fix: Skip Qt portal client startup in the chooser (#595)
- [ ] `b61280429` Feature: Let screen readers find and select files (#659)

### warren (omacom/gliff)

- [ ] `57c75193a` Fix: Restore a headless output's mode after a config reload
- [ ] `ea0156216` Fix: Keep the restored mode when the read after the restore fails
- [ ] `b23fd0ef0` Fix: Reduce the reload fix to setting the headless mode again
- [ ] `14577aed3` Fix: Bound Gliff's headless mode recovery retries
- [ ] `28e7acf70` Fix: Set the headless mode again without reading it back

### lure (WhySoBad/hyprland-preview-share-picker)

- [ ] `44a29869c` Fix: Skip outputs that cannot be built instead of aborting

### collar (omacom/omarchy-hyprland-titlebars)

- [ ] `f35ebbbb6` Feature: Draw the bar and its buttons from images
- [ ] `61f372d5b` Fix: Find fonts installed since Hyprland started
- [ ] `a9dccc6e4` Feature: Keep a bad image file from ending the session
- [ ] `332c2ed56` Feature: Leave out an image too large for Cairo to scale
- [ ] `ef8649d7e` Feature: Don't draw the bar's color under an opaque image
- [ ] `2d5d21a00` Feature: Draw picture frames around windows
- [ ] `c40423226` Feature: Leave no room for a frame that can't be drawn, and give it its own presses
- [ ] `4127ec77a` Feature: Say how much of a frame repeats, and meet the window at any scale
- [ ] `254df6699` Feature: Bound frames by what they draw, and follow live edits
- [ ] `c84e67f81` Fix: Look for fonts again when the titlebar font changes
- [ ] `7aedd712b` Fix: Run a window square up to its titlebar
- [ ] `1ca45cc9a` Fix: End the bar where a squared window starts

### burrow (omacom/omarchy-screensaver)

- [ ] `437982c0d` Fix: Embed the katakana the matrix effect rains
- [ ] `fddc5022c` Feature: Make the binary free of system dependencies
- [ ] `291296d95` Fix: Embed every character decrypt draws

### rouse (omacom/omarchy-splashd)

- [ ] `50e6d9aed` Feature: Build the boot splash on aquamarine
- [ ] `31c771021` Feature: Let a theme bring a picture for the unlock screen (#9)
- [ ] `f8fdca50c` Feature: Support high-res RGB QOI splash pictures up to 1920x1200 (#10)
- [ ] `cd5c98257` Feature: Play the frames of a theme's picture (#11)
- [ ] `d2a72b4bd` Fix: Fall back to a display's other modes when one is refused

### snare (omacom/omasnap)

- [ ] `ab3a39efc` Fix: fix(editor): honor shortcut visibility in windowed mode (#292)

### pelt (omacom/owe)

- [ ] `54bc019bd` Fix: Keep hypr sock_dir empty when HYPRLAND_INSTANCE_SIGNATURE is stale (#88)
- [ ] `5861e1deb` Fix: Give up on a background that keeps crashing the renderer (#80)
- [ ] `d54c5102d` Fix: Pause video wallpaper while screensaver overlay is active
- [ ] `018363bdc` Fix: fix: re-suspend backgrounds after shell restarts (#75)
- [ ] `a0d7935c3` Fix: Retry a missed screensaver layer query on the next refresh
- [ ] `15f9a501f` Fix: Preserve video aspect ratio in outgoing snapshots on mixed-orientation outputs (#90)
- [ ] `245571db8` Fix: Wait for a screen before timing out a background load (#87)
- [ ] `994f5aa18` Fix: Keep a playing background through the theme hook's refresh (#84)
- [ ] `a51f77637` Fix: Leave a failed background with the shell instead of polling behind it (#79)
- [ ] `ac595dd53` Fix: Stop mpv expanding a loop's whole EDL into its window title (#91)
- [ ] `2ce93d756` Fix: Handle late starts and restarts of UPower and logind (#78)
- [ ] `ec371d2cf` Fix: Pick up the battery state when UPower is slow to answer (#83)
