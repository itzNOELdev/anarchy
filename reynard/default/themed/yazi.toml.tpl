[app]
overall = { bg = "{{ background }}" }

[mgr]
cwd = { fg = "{{ accent }}" }
find_keyword = { fg = "{{ yellow }}", italic = true }
find_position = { fg = "{{ magenta }}", bg = "reset", italic = true }
marker_copied = { fg = "{{ green }}", bg = "{{ green }}" }
marker_cut = { fg = "{{ red }}", bg = "{{ red }}" }
marker_marked = { fg = "{{ cyan }}", bg = "{{ cyan }}" }
marker_selected = { fg = "{{ accent }}", bg = "{{ accent }}" }
count_copied = { fg = "{{ background }}", bg = "{{ green }}" }
count_cut = { fg = "{{ background }}", bg = "{{ red }}" }
count_selected = { fg = "{{ background }}", bg = "{{ accent }}" }
border_symbol = "│"
border_style = { fg = "{{ muted }}" }

[tabs]
active = { fg = "{{ background }}", bg = "{{ foreground }}", bold = true }
inactive = { fg = "{{ foreground }}", bg = "{{ lighter_background }}" }

[mode]
normal_main = { fg = "{{ background }}", bg = "{{ accent }}", bold = true }
normal_alt = { fg = "{{ accent }}", bg = "{{ darker_background }}" }
select_main = { fg = "{{ background }}", bg = "{{ green }}", bold = true }
select_alt = { fg = "{{ green }}", bg = "{{ darker_background }}" }
unset_main = { fg = "{{ background }}", bg = "{{ red }}", bold = true }
unset_alt = { fg = "{{ red }}", bg = "{{ darker_background }}" }

[indicator]
parent = { fg = "{{ background }}", bg = "{{ foreground }}" }
current = { fg = "{{ background }}", bg = "{{ accent }}" }
preview = { fg = "{{ background }}", bg = "{{ foreground }}" }

[status]
progress_label = { fg = "{{ foreground }}", bold = true }
progress_normal = { fg = "{{ green }}", bg = "{{ lighter_background }}" }
progress_error = { fg = "{{ yellow }}", bg = "{{ red }}" }
perm_type = { fg = "{{ accent }}" }
perm_read = { fg = "{{ yellow }}" }
perm_write = { fg = "{{ red }}" }
perm_exec = { fg = "{{ green }}" }
perm_sep = { fg = "{{ muted }}" }

[input]
border = { fg = "{{ accent }}" }
title = {}
value = {}
selected = { reversed = true }

[pick]
border = { fg = "{{ accent }}" }
active = { fg = "{{ magenta }}" }
inactive = {}

[confirm]
border = { fg = "{{ accent }}" }
title = { fg = "{{ accent }}" }
body = {}
list = {}
btn_yes = { reversed = true }
btn_no = {}

[cmp]
border = { fg = "{{ accent }}" }

[tasks]
border = { fg = "{{ accent }}" }
title = {}
hovered = { fg = "{{ magenta }}", bold = true }

[which]
border = { fg = "{{ accent }}" }
mask = {}
cand = { fg = "{{ cyan }}" }
rest = { fg = "{{ dark_foreground }}" }
desc = { fg = "{{ magenta }}" }
separator = " › "
separator_style = { fg = "{{ muted }}" }

[help]
border = { fg = "{{ accent }}" }
chord = { fg = "{{ cyan }}" }
action = { fg = "{{ dark_foreground }}" }
hovered = { bg = "{{ lighter_background }}", bold = true }

[notify]
title_info = { fg = "{{ cyan }}" }
title_warn = { fg = "{{ yellow }}" }
title_error = { fg = "{{ red }}" }

[filetype]
rules = [
  { mime = "**/image/*", fg = "{{ yellow }}" },
  { mime = "**/{audio,video}/*", fg = "{{ magenta }}" },
  { mime = "**/application/{zip,rar,7z*,tar,gzip,xz,zstd,bzip*,lzma,compress,archive,cpio,arj,xar,ms-cab*}", fg = "{{ red }}" },
  { mime = "**/application/{pdf,doc,rtf}", fg = "{{ cyan }}" },
  { url = "*", is = "orphan", bg = "{{ red }}" },
  { url = "*", is = "exec", fg = "{{ green }}" },
  { url = "*", is = "dummy", bg = "{{ red }}" },
  { url = "*/", is = "dummy", bg = "{{ red }}" },
  { url = "*/", fg = "{{ accent }}" },
]

[spot]
border = { fg = "{{ accent }}" }
title = { fg = "{{ accent }}" }
tbl_cell = { fg = "{{ accent }}", reversed = true }
tbl_col = { bold = true }

[icon]
conds = [
  { if = "orphan", text = "", fg = "{{ foreground }}" },
  { if = "link", text = "", fg = "{{ dark_foreground }}" },
  { if = "block", text = "", fg = "{{ yellow }}" },
  { if = "char", text = "", fg = "{{ yellow }}" },
  { if = "fifo", text = "", fg = "{{ yellow }}" },
  { if = "sock", text = "", fg = "{{ yellow }}" },
  { if = "sticky", text = "", fg = "{{ yellow }}" },
  { if = "dummy", text = "", fg = "{{ red }}" },
  { if = "dir", text = "", fg = "{{ accent }}" },
  { if = "exec", text = "", fg = "{{ green }}" },
  { if = "!dir", text = "", fg = "{{ foreground }}" },
]
