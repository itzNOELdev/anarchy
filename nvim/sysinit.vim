" Installed as /etc/xdg/nvim/sysinit.vim, which every Neovim reads, whether it
" came from mise or from Fedora. Fedora's own settings are kept first.
if filereadable('/usr/share/nvim/sysinit.vim')
  source /usr/share/nvim/sysinit.vim
endif

" A user with no Neovim config of their own gets Reynard's on first launch,
" once, and an unedited copy follows the version in the image. Neovim looks for
" the user's init file only after this runs, so it starts straight into the
" copy. Root and headless runs (scripts) are left alone.
lua << EOF
local config = vim.fn.stdpath("config")
local state = vim.env.XDG_STATE_HOME or (vim.env.HOME .. "/.local/state")
local function first_line(path)
  return vim.fn.filereadable(path) == 1 and vim.fn.readfile(path, "", 1)[1] or nil
end

if vim.uv.getuid() ~= 0
  and not vim.tbl_contains(vim.v.argv, "--headless")
  and vim.fn.executable("reynard-nvim-setup") == 1
then
  local has_config = vim.fn.filereadable(config .. "/init.lua") == 1
    or vim.fn.filereadable(config .. "/init.vim") == 1
  local has_marker = vim.fn.filereadable(state .. "/reynard/nvim-installed") == 1
  local command
  if not has_config and not has_marker then
    command = { "reynard-nvim-setup" }
  elseif has_config and has_marker
    and first_line(state .. "/reynard/nvim-installed") ~= first_line("/usr/share/reynard-nvim/version")
  then
    command = { "reynard-nvim-setup", "--update" }
  end
  if command then
    local result = vim.system(command, { text = true }):wait()
    if result.code ~= 0 then
      vim.notify("reynard-nvim-setup failed: " .. (result.stderr or ""), vim.log.levels.WARN)
    end
    -- Neovim cached its runtime search path before the config existed; setting
    -- the option again rebuilds it, so the new config's modules are found.
    vim.o.runtimepath = vim.o.runtimepath
  end
end
EOF
