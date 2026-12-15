-- Narrow compatibility aliases for WiiLÖVE.
-- WiiLÖVE is not a complete LÖVE 11.x runtime. This module intentionally
-- avoids pretending that unsupported GPU, canvas, or threaded APIs exist.

local WiiCompat = {}
local installedOnWii = false
local installedGraphics = nil
local wiiGraphics = nil
local wiiOrigin = nil

-- Detect the WiiLOVE runtime without depending on one fragile probe.
local function isWiiRuntime()
  local system = love and love.system
  if system and type(system.getConsole) == "function" then
    local ok, name = pcall(system.getConsole)
    if ok and name == "Wii" then return true end
  end
  if love and love.wiimote then return true end
  local g = love and love.graphics
  if g and type(g.isActive) ~= "function" then return true end
  return false
end

function WiiCompat.isWii()
  return installedOnWii
end

function WiiCompat.applyGameViewport()
  if not installedOnWii or not wiiGraphics or not wiiOrigin then return end
  wiiOrigin()
  wiiGraphics.scale(3, 3)
  wiiGraphics.translate(80 / 3, 8)
end

function WiiCompat.resetGraphicsTransform()
  if installedOnWii and wiiOrigin then wiiOrigin() end
end

local function installShims()
  local system = love and love.system
  installedOnWii = true
  _G.WII_HOME_PRESSED = false

  if system and type(system.getOS) ~= "function" then
    system.getOS = function() return "Wii" end
  end

  local graphics = love.graphics
  if graphics and type(graphics.setDefaultFilter) ~= "function" then
    graphics.setDefaultFilter = function(min, mag)
      min = min or "linear"
      mag = mag or min
      if min ~= "nearest" or mag ~= "nearest" then
        error("WiiLÖVE supports nearest-neighbour texture filtering only", 2)
      end
    end
  end

  -- 0007 supplies ImageData-aware newImage/newTexture. Keep a path-only
  -- fallback for builds that have not picked up that runtime patch.
  if graphics and type(graphics.newImage) ~= "function"
      and type(graphics.newTexture) == "function" then
    graphics.newImage = function(path)
      return graphics.newTexture(path)
    end
  end

  local function colorChannel(value)
    if type(value) == "number" and value >= 0 and value <= 1 then
      return math.floor(value * 255 + 0.5)
    end
    return value
  end
  local function normChannel(value)
    if type(value) ~= "number" then return value end
    if value > 1 then return value / 255 end
    return value
  end
  local function unpackColor(r, g, b, a)
    if type(r) == "table" then r, g, b, a = r[1], r[2], r[3], r[4] end
    if r == nil then r = 1 end
    if g == nil then g = 1 end
    if b == nil then b = 1 end
    if a == nil then a = 1 end
    return r, g, b, a
  end
  local function readColor(getter, fallback)
    if type(getter) ~= "function" then
      return { fallback[1], fallback[2], fallback[3], fallback[4] }
    end
    local ok, r, g, b, a = pcall(getter)
    if not ok or type(r) ~= "number" then
      return { fallback[1], fallback[2], fallback[3], fallback[4] }
    end
    return { normChannel(r), normChannel(g), normChannel(b), normChannel(a or 1) }
  end

  local state = {
    color = readColor(graphics and graphics.getColor, { 1, 1, 1, 1 }),
    background = readColor(graphics and graphics.getBackgroundColor, { 0, 0, 0, 1 }),
    lineWidth = 1,
    lineJoin = "miter",
  }

  if graphics and type(graphics.setColor) == "function" then
    local original = graphics.setColor
    graphics.setColor = function(...)
      local r, g, b, a = unpackColor(...)
      state.color = { normChannel(r), normChannel(g), normChannel(b), normChannel(a) }
      return original(colorChannel(r), colorChannel(g), colorChannel(b), colorChannel(a))
    end
  end

  if graphics and type(graphics.setBackgroundColor) == "function" then
    local original = graphics.setBackgroundColor
    graphics.setBackgroundColor = function(...)
      local r, g, b, a = unpackColor(...)
      state.background = { normChannel(r), normChannel(g), normChannel(b), normChannel(a) }
      return original(colorChannel(r), colorChannel(g), colorChannel(b), colorChannel(a))
    end
  end

  if graphics and type(graphics.clear) == "function" then
    local original = graphics.clear
    graphics.clear = function(...)
      if select("#", ...) == 0 or (...) == nil then
        local c = state.background
        return original(colorChannel(c[1]), colorChannel(c[2]),
          colorChannel(c[3]), colorChannel(c[4]))
      end
      local r, g, b, a = unpackColor(...)
      return original(colorChannel(r), colorChannel(g), colorChannel(b), colorChannel(a))
    end
  end

  if graphics then
    if type(graphics.isActive) ~= "function" then
      graphics.isActive = function() return true end
    end
    if type(graphics.getDimensions) ~= "function" then
      graphics.getDimensions = function()
        local w = type(graphics.getWidth) == "function" and graphics.getWidth() or 640
        local h = type(graphics.getHeight) == "function" and graphics.getHeight() or 480
        return w, h
      end
    end
    graphics.getBackgroundColor = function()
      local c = state.background
      return c[1], c[2], c[3], c[4]
    end
    graphics.getColor = function()
      local c = state.color
      return c[1], c[2], c[3], c[4]
    end

    -- GRRLIB really supports line width. Keep the native setter/getter in sync
    -- so querying and push("all") restore the actual rendered width.
    if type(graphics.setLineWidth) == "function" then
      local originalSetLineWidth = graphics.setLineWidth
      local originalGetLineWidth = graphics.getLineWidth
      local initialWidth = 1
      if type(originalGetLineWidth) == "function" then
        local ok, value = pcall(originalGetLineWidth)
        if ok and type(value) == "number" then initialWidth = value end
      end
      state.lineWidth = initialWidth
      graphics.setLineWidth = function(width)
        width = tonumber(width) or 1
        if width < 1 then width = 1 end
        if width > 255 then width = 255 end
        width = math.floor(width + 0.5)
        state.lineWidth = width
        return originalSetLineWidth(width)
      end
      graphics.getLineWidth = function()
        if type(originalGetLineWidth) == "function" then
          local ok, value = pcall(originalGetLineWidth)
          if ok and type(value) == "number" then state.lineWidth = value end
        end
        return state.lineWidth
      end
    else
      graphics.setLineWidth = function()
        error("WiiLÖVE cannot change line width on this runtime", 2)
      end
      graphics.getLineWidth = function() return state.lineWidth end
    end

    -- GRRLIB has no line-join API. Reject unsupported values rather than
    -- recording a setting that the renderer cannot honor.
    graphics.setLineJoin = function(join)
      join = join or "miter"
      if join ~= "miter" then
        error("WiiLÖVE supports only miter line joins", 2)
      end
      state.lineJoin = join
    end
    graphics.getLineJoin = function() return state.lineJoin end

    -- GRRLIB exposes a real anti-alias switch. LOVE line-style maps to it;
    -- this is a global GRRLIB setting, not a per-line shader effect.
    if type(graphics.setAntiAliasing) == "function" then
      local originalSetAA = graphics.setAntiAliasing
      local originalGetAA = graphics.getAntiAliasing
      local function isSmooth()
        if type(originalGetAA) == "function" then
          local ok, value = pcall(originalGetAA)
          if ok then return value and true or false end
        end
        return true
      end
      graphics.setLineStyle = function(style)
        style = style or "smooth"
        if style ~= "smooth" and style ~= "rough" then
          error("line style must be 'smooth' or 'rough'", 2)
        end
        return originalSetAA(style == "smooth")
      end
      graphics.getLineStyle = function()
        return isSmooth() and "smooth" or "rough"
      end
    else
      graphics.setLineStyle = function(style)
        if style ~= nil and style ~= "smooth" then
          error("WiiLÖVE cannot change line anti-aliasing on this runtime", 2)
        end
      end
      graphics.getLineStyle = function() return "smooth" end
    end

    -- This GRRLIB runtime has no programmable shader pipeline. Do not invent
    -- shader objects: accept the false/nil fallback and ignore unsupported
    -- objects with one warning so they cannot crash a guarded draw path.
    if type(graphics.setShader) ~= "function" then
      local warnedShader = false
      graphics.setShader = function(shader)
        if shader ~= nil and shader ~= false and not warnedShader then
          warnedShader = true
          print("[wiicompat] shader ignored: WiiLÖVE has no programmable shader pipeline")
        end
      end
    end
    if type(graphics.getShader) ~= "function" then
      graphics.getShader = function() return nil end
    end

    -- Native push/pop only stores the transform. Emulate "all" for the
    -- additional state actually exposed by WiiLÖVE: colors, line width,
    -- anti-aliasing, point size, deflicker, scissor and font.
    if type(graphics.push) == "function" and type(graphics.pop) == "function" then
      local origPush, origPop = graphics.push, graphics.pop
      local stack = {}
      local originalGetAA = graphics.getAntiAliasing
      local originalSetAA = graphics.setAntiAliasing
      graphics.push = function(stackType)
        local saved = false
        if stackType == "all" then
          local aa = true
          if type(originalGetAA) == "function" then
            local ok, value = pcall(originalGetAA)
            if ok then aa = value and true or false end
          end
          saved = {
            color = { state.color[1], state.color[2], state.color[3], state.color[4] },
            background = { state.background[1], state.background[2], state.background[3], state.background[4] },
            lineWidth = state.lineWidth,
            antiAliasing = aa,
            lineJoin = state.lineJoin,
          }
          if type(graphics.getPointSize) == "function" then
            local ok, value = pcall(graphics.getPointSize)
            if ok then saved.pointSize = value end
          end
          if type(graphics.getDeflicker) == "function" then
            local ok, value = pcall(graphics.getDeflicker)
            if ok then saved.deflicker = value end
          end
          if type(graphics.getScissor) == "function" then
            local ok, x, y, width, height = pcall(graphics.getScissor)
            if ok and x ~= nil then saved.scissor = { x, y, width, height } end
          end
          if type(graphics.getFont) == "function" then
            local ok, value = pcall(graphics.getFont)
            if ok then saved.font = value end
          end
        end
        local result = origPush()
        stack[#stack + 1] = saved
        return result
      end
      graphics.pop = function()
        if #stack == 0 then error("graphics state stack is empty", 2) end
        local saved = stack[#stack]
        local result = origPop()
        stack[#stack] = nil
        if saved then
          local c = saved.color
          graphics.setColor(c[1], c[2], c[3], c[4])
          c = saved.background
          graphics.setBackgroundColor(c[1], c[2], c[3], c[4])
          graphics.setLineWidth(saved.lineWidth)
          graphics.setLineJoin(saved.lineJoin)
          if type(originalSetAA) == "function" then originalSetAA(saved.antiAliasing) end
          if saved.pointSize ~= nil and type(graphics.setPointSize) == "function" then
            graphics.setPointSize(saved.pointSize)
          end
          if saved.deflicker ~= nil and type(graphics.setDeflicker) == "function" then
            graphics.setDeflicker(saved.deflicker ~= 0 and saved.deflicker ~= false)
          end
          if saved.scissor and type(graphics.setScissor) == "function" then
            graphics.setScissor(saved.scissor[1], saved.scissor[2],
              saved.scissor[3], saved.scissor[4])
          end
          if saved.font ~= nil and type(graphics.setFont) == "function" then
            graphics.setFont(saved.font)
          end
        end
        return result
      end
    end
  end

  wiiGraphics = graphics
  wiiOrigin = graphics and graphics.origin or nil

  love.homepressed = function()
    _G.WII_HOME_PRESSED = true
    local event = love.event
    if event and type(event.quit) == "function" then event.quit() end
  end

  return true
end

-- main.lua requires this module and also calls install() explicitly. Keep it
-- idempotent so that native methods are not wrapped twice.
function WiiCompat.install()
  local g = love and love.graphics
  if installedOnWii and installedGraphics == g then return true end
  if not isWiiRuntime() then return false end
  local ok, err = pcall(installShims)
  if not ok then
    installedOnWii = false
    print("[wiicompat] install failed: " .. tostring(err))
    return false
  end
  installedGraphics = g
  print("[wiicompat] compatibility shims installed")
  return true
end

function WiiCompat.eventPollIterator()
  local event = love and love.event
  if not event or type(event.poll) ~= "function" then
    return function() return nil end
  end
  if installedOnWii then return event.poll end
  return event.poll()
end

if _G.eventPollIterator == nil then
  _G.eventPollIterator = function() return WiiCompat.eventPollIterator() end
end

WiiCompat.install()
return WiiCompat
