-- Essential application bindings.
o.bind("SUPER + RETURN", "Terminal", o.launch_terminal())
o.bind("SUPER + SHIFT + RETURN", "Browser", { anarchy = "browser" })
o.bind("SUPER + SHIFT + F", "File manager", { anarchy = "files" })
o.bind("SUPER + ALT + SHIFT + F", "File manager (cwd)", { anarchy = "files-cwd" })
o.bind("SUPER + SHIFT + B", "Browser", { anarchy = "browser" })
o.bind("SUPER + SHIFT + ALT + B", "Browser (private)", { anarchy = "browser --private" })
o.bind("SUPER + SHIFT + N", "Editor", { anarchy = "editor" })
o.bind("SUPER + ALT + RETURN", "Tmux", { anarchy = "terminal-tmux" })
o.bind("SUPER + CTRL + RETURN", "Herdr", { anarchy = "terminal-herdr" })
if o.cmd_present("lazydocker") then
  o.bind("SUPER + SHIFT + D", "Docker", { tui = "anarchy-launch-docker-tui" })
end
