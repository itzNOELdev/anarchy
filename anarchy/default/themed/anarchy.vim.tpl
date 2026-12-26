" Vim in the current Anarchy theme's colors. The terminal's background shows
" through; gVim, which has none, gets the theme's.

let s:background = '{{ background }}'
let &background = str2nr(s:background[1:2], 16) + str2nr(s:background[3:4], 16) + str2nr(s:background[5:6], 16) < 384 ? 'dark' : 'light'
hi clear
if exists('syntax_on')
  syntax reset
endif
let g:colors_name = 'anarchy'
if has('termguicolors')
  set termguicolors
endif

execute 'hi Normal guifg={{ foreground }} guibg=' .. (has('gui_running') ? s:background : 'NONE') .. ' ctermfg=NONE ctermbg=NONE'
hi Comment guifg={{ muted }} gui=italic cterm=italic
hi Constant guifg={{ yellow }}
hi String guifg={{ green }}
hi Character guifg={{ cyan }}
hi Identifier guifg={{ foreground }}
hi Function guifg={{ blue }}
hi Statement guifg={{ magenta }} gui=NONE cterm=NONE
hi Operator guifg={{ cyan }}
hi PreProc guifg={{ magenta }}
hi Type guifg={{ yellow }} gui=NONE cterm=NONE
hi Special guifg={{ cyan }}
hi Delimiter guifg={{ mix foreground background 25% }}
hi Underlined guifg={{ blue }} gui=underline cterm=underline
hi Error guifg={{ red }} guibg=NONE
hi ErrorMsg guifg={{ red }} guibg=NONE
hi WarningMsg guifg={{ yellow }}
hi MoreMsg guifg={{ green }}
hi Question guifg={{ green }}
hi ModeMsg guifg={{ foreground }} gui=bold cterm=bold
hi Todo guifg={{ yellow }} guibg=NONE gui=bold cterm=bold
hi Title guifg={{ blue }} gui=bold cterm=bold
hi Directory guifg={{ blue }}
hi LineNr guifg={{ muted }} guibg=NONE
hi CursorLineNr guifg={{ foreground }} guibg=NONE gui=bold cterm=bold
hi CursorLine guibg={{ lighter_background }} gui=NONE cterm=NONE
hi CursorColumn guibg={{ lighter_background }}
hi ColorColumn guibg={{ lighter_background }}
hi SignColumn guifg={{ muted }} guibg=NONE
hi Folded guifg={{ muted }} guibg={{ lighter_background }}
hi FoldColumn guifg={{ muted }} guibg=NONE
hi NonText guifg={{ muted }}
hi SpecialKey guifg={{ muted }}
hi MatchParen guifg={{ yellow }} guibg=NONE gui=bold cterm=bold
hi Visual guifg={{ selection_foreground }} guibg={{ selection_background }} gui=NONE cterm=NONE
hi Search guifg={{ background }} guibg={{ yellow }} gui=NONE cterm=NONE
hi IncSearch guifg={{ background }} guibg={{ accent }} gui=NONE cterm=NONE
hi CurSearch guifg={{ background }} guibg={{ accent }} gui=NONE cterm=NONE
hi StatusLine guifg={{ background }} guibg={{ foreground }} gui=NONE cterm=NONE
hi StatusLineNC guifg={{ foreground }} guibg={{ lighter_background }} gui=NONE cterm=NONE
hi VertSplit guifg={{ muted }} guibg=NONE gui=NONE cterm=NONE
hi TabLine guifg={{ foreground }} guibg={{ lighter_background }} gui=NONE cterm=NONE
hi TabLineFill guifg={{ foreground }} guibg={{ lighter_background }} gui=NONE cterm=NONE
hi TabLineSel guifg={{ background }} guibg={{ accent }} gui=bold cterm=bold
hi Pmenu guifg={{ foreground }} guibg={{ lighter_background }}
hi PmenuSel guifg={{ background }} guibg={{ accent }} gui=NONE cterm=NONE
hi PmenuSbar guibg={{ lighter_background }}
hi PmenuThumb guibg={{ muted }}
hi WildMenu guifg={{ background }} guibg={{ accent }}
hi DiffAdd guifg={{ green }} guibg=NONE gui=NONE cterm=NONE
hi DiffChange guifg={{ blue }} guibg=NONE gui=NONE cterm=NONE
hi DiffDelete guifg={{ red }} guibg=NONE gui=NONE cterm=NONE
hi DiffText guifg={{ blue }} guibg={{ lighter_background }} gui=bold cterm=bold
hi Added guifg={{ green }}
hi Changed guifg={{ blue }}
hi Removed guifg={{ red }}
hi SpellBad guifg={{ red }} guibg=NONE gui=underline cterm=underline
hi SpellCap guifg={{ yellow }} guibg=NONE gui=underline cterm=underline
hi SpellRare guifg={{ magenta }} guibg=NONE gui=underline cterm=underline
hi SpellLocal guifg={{ cyan }} guibg=NONE gui=underline cterm=underline
