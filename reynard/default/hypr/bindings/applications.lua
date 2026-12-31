-- Essential application bindings.
o.bind("SUPER + RETURN", "Terminal", o.launch_terminal())
o.bind("SUPER + SHIFT + RETURN", "Browser", { reynard = "browser" })
o.bind("SUPER + SHIFT + F", "File manager", { reynard = "files" })
o.bind("SUPER + ALT + SHIFT + F", "File manager (cwd)", { reynard = "files-cwd" })
o.bind("SUPER + SHIFT + B", "Browser", { reynard = "browser" })
o.bind("SUPER + SHIFT + ALT + B", "Browser (private)", { reynard = "browser --private" })
o.bind("SUPER + SHIFT + N", "Editor", { reynard = "editor" })
o.bind("SUPER + ALT + RETURN", "Tmux", { reynard = "terminal-tmux" })
o.bind("SUPER + CTRL + RETURN", "Herdr", { reynard = "terminal-herdr" })
if o.cmd_present("lazydocker") then
  o.bind("SUPER + SHIFT + D", "Docker", { tui = "reynard-launch-docker-tui" })
end
