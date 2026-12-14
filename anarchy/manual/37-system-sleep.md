# Power & Sleep

This chapter covers how your machine saves power: the power profile it runs in and suspend (sleep, with your session kept in memory). Suspend is on by default, and if it misbehaves on your hardware, you can turn it off in the system menu. (Hibernate-to-disk swap volumes are not used on bootc images.)

### Power profiles

A power profile trades performance against battery life. On a laptop, Anarchy remembers your profile separately for plugged in and running on battery, and switches between the two as you plug and unplug. Out of the box that means performance on AC and balanced on battery.

The quickest way to change it is the power panel in the top bar (`Super + Ctrl + P`), which lists the profiles your machine offers. On supported laptops it also sets a charge limit, with a top-up to 100% for when you travel.

![The power panel showing battery charge, health, a day of battery history, and the three power profiles](images/power-panel.webp)

From the terminal:

| Command | What it does |
| --- | --- |
| `anarchy powerprofiles list` | Shows the profiles your machine offers |
| `anarchy powerprofiles set autodetect power-saver` | Sets the profile for the state you're currently in |
| `anarchy powerprofiles set battery power-saver` | Sets the profile for a state by name, without unplugging anything |

Whatever you pick is what you'll get back the next time you're in that state.

On a machine with very little memory, or one that should give everything it has to a single job, you can run Anarchy without the top bar, panels, and animations at all. See [Tiny](50-troubleshooting.md#the-desktop-wont-start-or-the-machine-has-too-little-memory-for-it).

### Toggle suspend

Suspend is in the system menu, under _System_ in the Anarchy menu or on `Super + Esc`. Closing a laptop's lid on battery suspends too (see [monitors](34-monitors.md#extending-and-mirroring-laptop-displays) for what the lid does when you're plugged in).

If suspend doesn't work consistently on your machine, run `anarchy toggle suspend` in the terminal to hide the option from the system menu. The same command brings it back.
