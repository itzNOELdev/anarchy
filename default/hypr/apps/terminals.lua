-- Define terminal tag so themes and bindings can single terminals out. Anarchy
-- launches TUIs and its own terminal windows under dedicated app-ids
-- (org.anarchy.btop, org.anarchy.terminal, TUI.float, ...), so match those too.
-- The class is matched in full, so foot's other app-id needs spelling out.
o.window(
  "(Alacritty|kitty|com.mitchellh.ghostty|foot|org\\.codeberg\\.dnkl\\.foot|wezterm|org\\.anarchy\\..*|TUI\\..*)",
  { tag = "+terminal" }
)
