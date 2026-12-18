-- Wii platform detection, narrow WiiLÖVE aliases and input aggregation.
-- Self-contained: luajit tests/engine/platform_wii_test.lua

package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local eq = T.eq
local savedLove = _G.love

local lastColor, lastBackground, lastClear
local transformCalls, drawCalls = {}, {}
_G.love = {
  system = { getConsole = function() return "Wii" end },
  graphics = {
    newTexture = function(path) return "texture:" .. path end,
    origin = function() transformCalls[#transformCalls + 1] = "origin" end,
    translate = function(x, y) transformCalls[#transformCalls + 1] = {"translate", x, y} end,
    scale = function(x, y) transformCalls[#transformCalls + 1] = {"scale", x, y} end,
    setCanvas = function() error("Wii direct renderer must not switch canvases") end,
    newCanvas = function() error("Wii direct renderer must not allocate canvases") end,
    newShader = function() error("Wii direct renderer must not create shaders") end,
    newSpriteBatch = function() error("Wii direct renderer must not create sprite batches") end,
    newQuad = function(...) return {args = {...}} end,
    draw = function(image, quad, x, y)
      drawCalls[#drawCalls + 1] = {image = image, quad = quad, x = x, y = y}
    end,
    rectangle = function() end,
    setColor = function(...) lastColor = {...} end,
    setBackgroundColor = function(...) lastBackground = {...} end,
    clear = function(...) lastClear = {...} end,
  },
}
package.loaded["src.platform.WiiCompat"] = nil
local WiiCompat = require("src.platform.WiiCompat")
eq(type(_G.eventPollIterator), "function", "Wii event iterator global bridge is registered")
eq(WiiCompat.install(), true, "WiiLÖVE detected")
eq(WiiCompat.isWii(), true, "Wii runtime state exposed")
eq(love.system.getOS(), "Wii", "LÖVE OS compatibility name")
WiiCompat.applyGameViewport()
eq(transformCalls[1], "origin", "direct renderer resets GRRLIB transform")
eq(transformCalls[2][1], "scale", "direct renderer applies integer scale")
eq(transformCalls[2][2], 3, "direct renderer uses crisp 3x scale")
eq(transformCalls[3][1], "translate", "direct renderer centres game viewport")
eq(transformCalls[3][2], 80 / 3, "direct renderer horizontal letterbox")
eq(transformCalls[3][3], 8, "direct renderer vertical letterbox")
WiiCompat.resetGraphicsTransform()
eq(transformCalls[4], "origin", "direct renderer restores native screen transform")
transformCalls = {}
eq(love.graphics.newImage("icon.png"), "texture:icon.png", "image alias")
love.graphics.setDefaultFilter("nearest", "nearest")
local linearOk = pcall(love.graphics.setDefaultFilter, "linear", "linear")
eq(linearOk, false, "unsupported linear filtering is rejected")
love.graphics.setColor(1, 0.5, 0, 1)
eq(lastColor[1], 255, "normalized red channel")
eq(lastColor[2], 128, "normalized green channel")
eq(lastColor[3], 0, "normalized blue channel")
eq(lastColor[4], 255, "normalized alpha channel")
love.graphics.setBackgroundColor(0.25, 0.5, 0.75, 1)
eq(lastBackground[1], 64, "background color conversion")
love.graphics.clear(0, 0, 0, 1)
eq(lastClear[4], 255, "clear alpha conversion")
love.graphics.setColor(255, 128, 0, 255)
eq(lastColor[1], 255, "byte-valued colors preserved")
eq(lastColor[2], 128, "byte-valued color channels preserved")

-- The Gen1 direct-render path must initialize without allocating a Canvas,
-- draw each pass to GRRLIB's EFB, and never invoke missing canvas APIs.
local passCalls = {}
package.loaded["src.render.Zoom"] = { offset = 0 }
package.loaded["src.render.Tilt"] = { active = function() return false end }
package.loaded["src.render.PaletteFX"] = {
  clearTrueColor = function() end,
  clearSpriteRedraws = function() end,
  setShadeMap = function() end,
  setFadeObp = function() end,
  setPass = function(value) passCalls[#passCalls + 1] = value end,
}
package.loaded["src.render.Pipelines"] = {}
package.loaded["src.render.PixelCanvas"] = {
  new = function() error("Wii direct renderer must not allocate PixelCanvas") end,
}
package.loaded["src.mods.Runtime"] = {}
package.loaded["src.render.GameViewport"] = {
  setTarget = function() error("Wii direct renderer must not set a Canvas target") end,
}
package.loaded["src.core.FaithfulRes"] = {}
package.loaded["src.core.ScreenPosition"] = {}
package.loaded["src.render.Playfield"] = {}
package.loaded["src.render.Renderer"] = nil
local Renderer = require("src.render.Renderer")
Renderer:init()
eq(Renderer.directWii, true, "Wii renderer selects direct GRRLIB path")
eq(Renderer.canvas, nil, "Wii renderer allocates no UI canvas")
Renderer:beginFrame(false)
eq(lastClear[1], 0, "Wii direct frame clears the physical display")
Renderer:beginWorldPass()
Renderer:endWorldPass()
local viewport = Renderer:endFrame()
eq(viewport.scale, 3, "Wii direct frame reports 3x output scale")
eq(viewport.gameX, 80, "Wii direct frame is horizontally centred")
eq(viewport.gameY, 24, "Wii direct frame is vertically centred")
package.loaded["src.render.Renderer"] = nil
-- Map tiles also need a no-SpriteBatch path: the vanilla WiiLÖVE graphics
-- module can draw textures/quads but cannot allocate SpriteBatch objects.
local fakeAtlas = { getDimensions = function() return 32, 32 end }
package.loaded["src.render.Assets"] = {
  image = function() return fakeAtlas end,
  register = function() end,
}
package.loaded["src.render.PaletteFX"] = {}
package.loaded["src.render.AtlasBake"] = {}
package.loaded["src.render.AtlasPrefetch"] = {}
package.loaded["src.core.FixedStep"] = { STEP = 1 / 60 }
package.loaded["src.render.TileRenderer"] = nil
local TileRenderer = require("src.render.TileRenderer")
local block = {}
for i = 1, 16 do block[i] = i - 1 end
local map = {
  def = { tileset = "OVERWORLD", width = 2, height = 2 },
  tileset = { image = "tiles.png", tilesPerRow = 4, blocks = { block } },
  blockAt = function() return 0 end,
}
local tileRenderer = TileRenderer.new(map, nil)
tileRenderer:drawWindow(0, 0, 16, 16)
eq(#drawCalls, 9, "Wii draws only visible map tiles directly")
eq(drawCalls[1].x, 0, "direct tile first column")
eq(drawCalls[1].y, 0, "direct tile first row")
eq(drawCalls[2].x, 8, "direct tile advances by one 8px tile")
eq(drawCalls[4].y, 8, "direct tile advances to next row")
tileRenderer:drawBorderFill(0, 0, 160, 144)
eq(lastColor[1], 255, "direct map border restores white drawing color")
package.loaded["src.render.TileRenderer"] = nil
package.loaded["src.render.Assets"] = nil
package.loaded["src.render.PaletteFX"] = nil
package.loaded["src.render.AtlasBake"] = nil
package.loaded["src.render.AtlasPrefetch"] = nil
package.loaded["src.core.FixedStep"] = nil
package.loaded["src.render.Zoom"] = nil
package.loaded["src.render.Tilt"] = nil
package.loaded["src.render.PaletteFX"] = nil
package.loaded["src.render.Pipelines"] = nil
package.loaded["src.render.PixelCanvas"] = nil
package.loaded["src.mods.Runtime"] = nil
package.loaded["src.render.GameViewport"] = nil
package.loaded["src.core.FaithfulRes"] = nil
package.loaded["src.core.ScreenPosition"] = nil
package.loaded["src.render.Playfield"] = nil
local quitRequested = false
love.event = { quit = function() quitRequested = true end }
love.homepressed()
eq(quitRequested, true, "HOME requests orderly application quit")
local wiiPoll = function() end
love.event.poll = wiiPoll
eq(WiiCompat.eventPollIterator(), wiiPoll, "Wii event poll is used as iterator")
eq(_G.eventPollIterator(), wiiPoll, "global Wii event poll bridge is callable")

package.loaded["src.core.Platform"] = nil
local Platform = require("src.core.Platform")
Platform._resetForTests()
local caps = Platform.detect()
eq(caps.os, "Wii", "Wii platform name")
eq(caps.wii, true, "Wii platform flag")
eq(caps.console, true, "Wii is a console")
eq(caps.canSpawnProcess, false, "cannot spawn host processes")
eq(caps.networkValidated, false, "network/updater gated")
eq(caps.canFetchRemote, false, "no HTTP bridge")
eq(Platform.isWii(), true, "isWii helper")

local held = {}
_G.love = {
  keypressed = function(key) held[key] = true end,
  keyreleased = function(key) held[key] = nil end,
  wiimote = {
    isConnected = function(id) return id == 0 or id == 1 end,
    getExtension = function(id) return id == 0 and "Nunchuk" or "Classic Controller" end,
    isDown = function(id, button)
      if id == 0 then return button == "up" or button == "a" or button == "c" or button == "+" end
      return button == "a"
    end,
    isClassicDown = function(id, button) return id == 1 and (button == "right" or button == "+") end,
  },
}
package.loaded["src.platform.WiiInput"] = nil
local WiiInput = require("src.platform.WiiInput")
eq(WiiInput.update(), true, "controller poll succeeds")
eq(held.up, true, "Wiimote D-pad maps to movement")
eq(held.z, true, "Wiimote A maps to game A")
eq(held.q, true, "Nunchuk C maps to L")
eq(held.kpenter, true, "Wii Remote Plus maps to Start, not A")
eq(held["return"], nil, "Wii Remote Plus does not trigger A")
eq(held.right, true, "Classic Controller maps digital D-pad")
_G.love.wiimote.isConnected = function(id) return id == 1 end
_G.love.wiimote.isDown = function(id, button) return id == 1 and button == "a" end
eq(WiiInput.update(), true, "second poll succeeds")
eq(held.z, true, "remaining remote retains A")
_G.love.wiimote.isConnected = function() return false end
WiiInput.update()
eq(held.z, nil, "A released after all remotes release")
eq(held.up, nil, "movement released on disconnect")

_G.love = { system = { getOS = function() return "Linux" end } }
package.loaded["src.platform.WiiCompat"] = nil
local DesktopCompat = require("src.platform.WiiCompat")
eq(DesktopCompat.install(), false, "desktop runtime unchanged")
local desktopIterator = function() end
_G.love.event = { poll = function() return desktopIterator end }
eq(DesktopCompat.eventPollIterator(), desktopIterator, "desktop poll returns iterator")

_G.love = savedLove
package.loaded["src.core.Platform"] = nil
package.loaded["src.platform.WiiCompat"] = nil
package.loaded["src.platform.WiiInput"] = nil
T.finish()
