-- Reads JSON, for the files Reynard's commands write. Anything that isn't JSON
-- reads as nil rather than stopping the configuration.

local M = {}

local ESCAPES = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }

local value

local function skip(text, at)
  return text:find("[^ \t\r\n]", at) or #text + 1
end

local function string_at(text, at)
  local out, from = {}, at + 1
  while true do
    local stop = text:find('["\\]', from) or error("unfinished string")
    out[#out + 1] = text:sub(from, stop - 1)
    if text:sub(stop, stop) == '"' then
      return table.concat(out), stop + 1
    end
    local escape = text:sub(stop + 1, stop + 1)
    if escape == "u" then
      local code = tonumber(text:sub(stop + 2, stop + 5), 16) or error("bad escape")
      from = stop + 6
      local low = text:match("^\\u([dD][c-fC-F]%x%x)", from)
      if code >= 0xD800 and code < 0xDC00 and low then
        code = 0x10000 + (code - 0xD800) * 0x400 + tonumber(low, 16) - 0xDC00
        from = from + 6
      end
      out[#out + 1] = utf8.char(code)
    else
      out[#out + 1] = ESCAPES[escape] or error("bad escape")
      from = stop + 2
    end
  end
end

-- What is between two brackets, one `read` at a time.
local function items(text, at, close, read)
  at = skip(text, at + 1)
  if text:sub(at, at) == close then
    return at + 1
  end
  while true do
    at = skip(text, read(at))
    local char = text:sub(at, at)
    if char == close then
      return at + 1
    elseif char ~= "," then
      error("expected a comma")
    end
    at = skip(text, at + 1)
  end
end

function value(text, at)
  at = skip(text, at)
  local char = text:sub(at, at)
  if char == '"' then
    return string_at(text, at)
  elseif char == "{" then
    local object = {}
    return object, items(text, at, "}", function(from)
      if text:sub(from, from) ~= '"' then
        error("expected a name")
      end
      local name, after = string_at(text, from)
      after = skip(text, after)
      if text:sub(after, after) ~= ":" then
        error("expected a colon")
      end
      local item
      item, after = value(text, after + 1)
      object[name] = item
      return after
    end)
  elseif char == "[" then
    local array = {}
    return array, items(text, at, "]", function(from)
      local item, after = value(text, from)
      array[#array + 1] = item
      return after
    end)
  end
  for word, meaning in pairs({ ["true"] = true, ["false"] = false }) do
    if text:sub(at, at + #word - 1) == word then
      return meaning, at + #word
    end
  end
  if text:sub(at, at + 3) == "null" then
    return nil, at + 4
  end
  local number = text:match("^-?%d+%.?%d*[eE]?[+-]?%d*", at)
  local read = number and (math.tointeger(tonumber(number)) or tonumber(number)) or error("expected a value")
  return read, at + #number
end

function M.decode(text)
  local ok, read, after = pcall(value, text or "", 1)
  if ok and skip(text, after) > #text then
    return read
  end
  return nil
end

return M
