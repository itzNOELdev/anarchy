-- The Copilot key is Jill's: a tap opens or closes her card, or offers to turn
-- her on, a quick second one starts a hands-free conversation, and held it talks
-- to her until it is let go.
local paths = require("default.hypr.paths")

function o.jill_enabled()
  if o.tiny() then
    return false
  end

  local socket = io.open(paths.home .. "/.config/systemd/user/sockets.target.wants/reynard-jill.socket", "r")
  if socket then
    socket:close()
  end
  return socket ~= nil
end

if not o.tiny() then
  local on = o.jill_enabled()
  -- Whether she listens for as long as the key is down, whether this press of it
  -- was one to talk, and whether a tap has only just been.
  local held, talked, quick = false, false, nil

  local function summon(payload)
    hl.exec_cmd("reynard-shell -q shell summon reynard.jill '" .. payload .. "'")
  end

  local function let_go(key)
    if held then
      held = false
      summon('{"talk":"' .. key .. '"}')
    end
  end

  -- The first tap has opened her card, so the second needs no wait before it.
  local function tap()
    if talked then
      talked = false
    elseif quick then
      quick = nil
      if on then
        summon('{"talk":"tap"}')
      end
    else
      local this = {}
      quick = this
      hl.timer(function()
        if quick == this then
          quick = nil
        end
      end, { type = "oneshot", timeout = 400 })
      if on then
        summon('{"toggle":true}')
      else
        hl.exec_cmd("reynard-jill-open --if-on")
      end
    end
  end

  -- The key sends Super + Shift + F23, and keeps the modifiers down while it is
  -- held. Its tap runs on release, and only if no other key was let go meanwhile.
  local copilot = "SUPER + SHIFT + code:201"
  o.bind(copilot, "Jill", tap, { release = true })

  if on then
    o.bind(copilot, nil, function()
      held, talked = true, true
      summon('{"talk":"down"}')
    end, { long_press = true })
    o.bind("code:201", nil, function() let_go("up") end,
      { release = true, transparent = true, non_consuming = true, ignore_mods = true })

    -- Another key makes it a shortcut and not a question.
    hl.on("input.keyboard.key", function(_, _, state)
      if state == 1 then
        let_go("cancel")
        talked = false
      end
    end)
  end
end
