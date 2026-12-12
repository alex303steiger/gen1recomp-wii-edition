-- Narrow compatibility aliases for WiiLÖVE.
-- WiiLÖVE is not a complete LÖVE 11.x runtime. This module intentionally
-- avoids stubbing canvases, shaders, data codecs, mounts or threaded audio.

local WiiCompat = {}

function WiiCompat.install()
  local system = love and love.system
  if not system or type(system.getConsole) ~= "function" then return false end

  local ok, consoleName = pcall(system.getConsole)
  if not ok or consoleName ~= "Wii" then return false end

  if type(system.getOS) ~= "function" then
    system.getOS = function() return "Wii" end
  end

  local graphics = love.graphics
  if graphics and type(graphics.newImage) ~= "function"
      and type(graphics.newTexture) == "function" then
    graphics.newImage = function(path)
      return graphics.newTexture(path)
    end
  end

  return true
end

return WiiCompat
