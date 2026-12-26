-- Nothing behind a see-through window or the shell is blurred, which every
-- frame costs time on a slow GPU. Glassy checks this itself
-- (default/hypr/glass.lua).
hl.config({
  decoration = {
    blur = {
      enabled = false,
    },
  },
})
