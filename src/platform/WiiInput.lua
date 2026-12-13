-- Poll WiiLÖVE's Wii Remote API and translate digital controls into the
-- engine's existing keyboard event path. This keeps launcher, importer and
-- gameplay on the same callbacks.
--
-- WiiLÖVE exposes Wii Remote buttons, Nunchuk C/Z and Classic Controller
-- digital buttons. Its public API does not expose analog sticks or GameCube
-- controller input.

local WiiInput = {}

local REMOTE_KEYS = {
  up = "up", down = "down", left = "left", right = "right",
  a = "z", b = "x", ["+"] = "kpenter", ["-"] = "tab",
  ["1"] = "q", ["2"] = "e",
}
local NUNCHUK_KEYS = { c = "q", z = "e" }
local CLASSIC_KEYS = {
  up = "up", down = "down", left = "left", right = "right",
  a = "z", b = "x", ["+"] = "kpenter", ["-"] = "tab",
  x = "q", y = "e", l = "q", zl = "q", r = "e", zr = "e",
}

local previous = {}

local function callBoolean(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, value = pcall(fn, ...)
  return ok and value == true
end

local function collect(desired, id, bindings, fn)
  for button, key in pairs(bindings) do
    if callBoolean(fn, id, button) then desired[key] = true end
  end
end

local function dispatch(key, pressed)
  local callback
  if love then callback = pressed and love.keypressed or love.keyreleased end
  if type(callback) == "function" then callback(key) end
end

function WiiInput.update()
  local api = love and love.wiimote
  if type(api) ~= "table" or type(api.isConnected) ~= "function"
      or type(api.isDown) ~= "function" then return false end

  local desired = {}
  for id = 0, 3 do
    if callBoolean(api.isConnected, id) then
      collect(desired, id, REMOTE_KEYS, api.isDown)
      local extension
      if type(api.getExtension) == "function" then
        local ok, value = pcall(api.getExtension, id)
        if ok then extension = value end
      end
      if extension == "Nunchuk" then
        collect(desired, id, NUNCHUK_KEYS, api.isDown)
      elseif extension == "Classic Controller" and type(api.isClassicDown) == "function" then
        collect(desired, id, CLASSIC_KEYS, api.isClassicDown)
      end
    end
  end

  -- Aggregate all slots first; one remote releasing must not clear another's
  -- identical held button.
  for key in pairs(desired) do
    if not previous[key] then dispatch(key, true) end
  end
  for key in pairs(previous) do
    if not desired[key] then dispatch(key, false) end
  end
  previous = desired
  return true
end

function WiiInput.reset()
  for key in pairs(previous) do dispatch(key, false) end
  previous = {}
end

return WiiInput
