-- Narrow compatibility aliases for WiiLÖVE.
-- WiiLÖVE is not a complete LÖVE 11.x runtime. This module intentionally
-- avoids stubbing canvases, shaders, data codecs, mounts or threaded audio.

local WiiCompat = {}
local installedOnWii = false
local wiiGraphics = nil
local wiiOrigin = nil

function WiiCompat.isWii()
  return installedOnWii
end

function WiiCompat.applyGameViewport()
  if not installedOnWii or not wiiGraphics or not wiiOrigin then return end
  -- Native 640x480 output, integer 3x pixels, centred 160x144 playfield.
  wiiOrigin()
  -- GRRLIB composes transforms in call order (post-multiply): scale first,
  -- then translate in game units so the physical offset is (80, 24).
  wiiGraphics.scale(3, 3)
  wiiGraphics.translate(80 / 3, 8)
end

function WiiCompat.resetGraphicsTransform()
  if installedOnWii and wiiOrigin then wiiOrigin() end
end

function WiiCompat.install()
  local system = love and love.system
  if not system or type(system.getConsole) ~= "function" then return false end

  local ok, consoleName = pcall(system.getConsole)
  if not ok or consoleName ~= "Wii" then return false end

  installedOnWii = true
  _G.WII_HOME_PRESSED = false

  if type(system.getOS) ~= "function" then
    system.getOS = function() return "Wii" end
  end

  local graphics = love.graphics
  -- WiiLÖVE's GRRLIB texture path uses nearest-neighbour sampling and does
  -- not expose LÖVE's mutable default-filter state. main.lua calls this
  -- unconditionally during love.load; leaving it absent aborts startup
  -- before the launcher or ROM importer can be created. Preserve the game's
  -- requested pixel-art mode and reject unsupported filtering explicitly.
  if graphics and type(graphics.setDefaultFilter) ~= "function" then
    graphics.setDefaultFilter = function(min, mag)
      min = min or "linear"
      mag = mag or min
      if min ~= "nearest" or mag ~= "nearest" then
        error("WiiLÖVE supports nearest-neighbour texture filtering only", 2)
      end
    end
  end
  if graphics and type(graphics.newImage) ~= "function"
      and type(graphics.newTexture) == "function" then
    graphics.newImage = function(path)
      return graphics.newTexture(path)
    end
  end

  -- WiiLÖVE's GRRLIB wrappers accept byte colors (0-255), while LÖVE 11.x
  -- game code supplies normalized channels (0-1). Convert only normalized
  -- values so existing byte-valued calls remain unchanged.
  local function colorChannel(value)
    if type(value) == "number" and value >= 0 and value <= 1 then
      return math.floor(value * 255 + 0.5)
    end
    return value
  end
  local function wrapColor(name)
    if not graphics or type(graphics[name]) ~= "function" then return end
    local original = graphics[name]
    graphics[name] = function(r, g, b, a)
      return original(colorChannel(r), colorChannel(g),
        colorChannel(b), colorChannel(a))
    end
  end
  wrapColor("setColor")
  wrapColor("setBackgroundColor")
  wrapColor("clear")

  -- Gen1Recomp's native renderer is canvas-based, while WiiLÖVE only exposes
  -- immediate GRRLIB drawing. On Wii, keep the original 160x144 game-space
  -- coordinates and map them to a centred, integer 3x viewport on 640x480.
  -- Renderer.lua's Wii path draws directly to the EFB and never composites
  -- canvases, so this transform is the actual display scale, not a fake
  -- canvas implementation.
  wiiGraphics = graphics
  wiiOrigin = graphics and graphics.origin or nil

  -- WiiLÖVE sends HOME as a separate event. Queue the ordinary quit event
  -- so the application's love.quit callback can perform its cleanup.
  love.homepressed = function()
    _G.WII_HOME_PRESSED = true
    local event = love.event
    if event and type(event.quit) == "function" then event.quit() end
  end

  return true
end

-- LÖVE 11.x calls poll() to obtain an iterator; WiiLÖVE uses poll itself as
-- the iterator. This keeps custom event loops portable without changing the
-- runtime's public API.
function WiiCompat.eventPollIterator()
  local event = love and love.event
  if not event or type(event.poll) ~= "function" then
    return function() return nil end
  end
  if installedOnWii then return event.poll end
  return event.poll()
end

-- The game loop historically calls eventPollIterator as a global. Publish
-- a small forwarding function as a compatibility bridge, while main.lua also
-- captures the module function locally so startup no longer depends on globals.
_G.eventPollIterator = function()
  return WiiCompat.eventPollIterator()
end

return WiiCompat
