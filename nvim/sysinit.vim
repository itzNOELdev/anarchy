" Installed as /etc/xdg/nvim/sysinit.vim, which Neovim reads in place of
" Fedora's /usr/share/nvim/sysinit.vim, so Fedora's settings are kept first.
if filereadable('/usr/share/nvim/sysinit.vim')
  source /usr/share/nvim/sysinit.vim
endif

" A user with no Neovim config of their own gets Anarchy's on first launch,
" once. Neovim looks for the user's init file only after this runs, so it
" starts straight into the copy. Root and headless runs (scripts) are left
" alone.
lua << EOF
local config = vim.fn.stdpath("config")
local state = vim.env.XDG_STATE_HOME or (vim.env.HOME .. "/.local/state")
if vim.fn.filereadable(state .. "/anarchy/nvim-installed") == 0
  and vim.fn.filereadable(config .. "/init.lua") == 0
  and vim.fn.filereadable(config .. "/init.vim") == 0
  and vim.uv.getuid() ~= 0
  and not vim.tbl_contains(vim.v.argv, "--headless")
  and vim.fn.executable("anarchy-nvim-setup") == 1
then
  local result = vim.system({ "anarchy-nvim-setup" }, { text = true }):wait()
  if result.code ~= 0 then
    vim.notify("anarchy-nvim-setup failed: " .. (result.stderr or ""), vim.log.levels.WARN)
  end
  -- Neovim cached its runtime search path before the config existed; setting
  -- the option again rebuilds it, so the new config's modules are found.
  vim.o.runtimepath = vim.o.runtimepath
end
EOF
